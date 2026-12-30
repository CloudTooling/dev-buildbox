# renovate: datasource=docker depName=eclipse-temurin allowedVersions=<18.0.0
ARG JDK17_VERSION=17.0.21.1_2-jdk

FROM eclipse-temurin:$JDK17_VERSION AS jdk17-full
FROM eclipse-temurin:25-ubi10-minimal AS jdk21-full
FROM bats/bats:1.14.0 AS bats-cli
FROM eclipse-temurin:25.0.5.1_2-jdk AS jdk25-full
FROM ghcr.io/helmfile/helmfile:v1.10.0 AS helmfile
FROM gitlab/glab:v1.141.0 AS glab-cli
FROM m13t/glab-docs:1.2.1 AS glab-docs
FROM jnorwood/helm-docs:v1.16.1 AS helm-docs

# Strip jmods (only needed for jlink) to slim down the JDKs
FROM jdk17-full AS jdk17
RUN rm -rf /opt/java/openjdk/jmods
FROM jdk21-full AS jdk21
RUN rm -rf /opt/java/openjdk/jmods
FROM jdk25-full AS jdk25
RUN rm -rf /opt/java/openjdk/jmods

FROM cloudtooling/dev-buildbox-base:0.2.3

ARG BUILD_DATE
ARG IMAGE_VERSION

LABEL org.opencontainers.image.authors='Martin Reinhardt (martin@m13t.de)' \
    org.opencontainers.image.created=$BUILD_DATE \
    org.opencontainers.image.version=$IMAGE_VERSION \
    org.opencontainers.image.url='https://github.com/CloudTooling/dev-buildbox' \
    org.opencontainers.image.documentation='https://github.com/CloudTooling/dev-buildbox' \
    org.opencontainers.image.source='https://github.com/CloudTooling/dev-buildbox.git' \
    org.opencontainers.image.licenses='MIT'

ENV BUILD_DATE=$BUILD_DATE
ENV IMAGE_VERSION=$IMAGE_VERSION

ENV PIP_BREAK_SYSTEM_PACKAGES="1"
ENV JAVA_17_HOME="/opt/java/openjdk17"
ENV JAVA_21_HOME="/opt/java/openjdk21"
ENV JAVA_25_HOME="/opt/java/openjdk25"
ENV JAVA_HOME="$JAVA_17_HOME"
ENV PATH="${JAVA_17_HOME}/bin:${PATH}"
ENV MAVEN_HOME="/opt/maven"

# renovate: datasource=maven depName=org.owasp:dependency-check-maven versioning=maven
ARG MAVEN_OWASP_DEPENDENCY_CHECK_PLUGIN_VERSION="13.1.0"

# renovate: datasource=maven depName=org.apache.maven:apache-maven versioning=maven
ARG MAVEN_VERSION="3.10.3"

# renovate: datasource=github-tags depName=google/go-containerregistry extractVersion=^v(?<version>.*)$
ARG GCR_TOOLS_VERSION="0.22.1"

# renovate: datasource=github-tags depName=kubernetes/kubernetes extractVersion=^v(?<version>.*)$
ARG KUBECTL_VERSION="1.38.0"

# renovate: datasource=docker depName=node
ARG NODE_MAJOR_VERSION="26.15.1"

# renovate: datasource=github-tags depName=nvm-sh/nvm
ARG NVM_VERSION="0.42.0"

# renovate: datasource=github-tags depName=orhun/git-cliff
ARG GIT_CLIFF_VERSION="2.14.2"

# Add JDK 17
COPY --from=jdk17 /opt/java/openjdk $JAVA_17_HOME

# Add JDK 21
COPY --from=jdk21 /opt/java/openjdk $JAVA_21_HOME

# Add JDK 25
COPY --from=jdk25 /opt/java/openjdk $JAVA_25_HOME

# Create a script file sourced by both interactive and non-interactive bash shells
ENV BASH_ENV=/root/.bash_env
RUN touch "${BASH_ENV}" && echo '. "${BASH_ENV}"' >> ~/.bashrc

# Base tools
RUN apt-get update -y &&\
  apt-get upgrade -y &&\
  apt-get install -y wget zip ruby git git-secret gnupg dos2unix curl pandoc && gem install --no-document bundler-audit &&\
  # Maven (not from apt, which would pull in an additional JRE)
  curl -fsSL --retry 5 --retry-all-errors "https://repo.maven.apache.org/maven2/org/apache/maven/apache-maven/${MAVEN_VERSION}/apache-maven-${MAVEN_VERSION}-bin.tar.gz" | tar -xz -C /opt && mv "/opt/apache-maven-${MAVEN_VERSION}" "${MAVEN_HOME}" && ln -s "${MAVEN_HOME}/bin/mvn" /usr/local/bin/mvn &&\
  # Install Go Containerregistry Tool, e.g. cran
  curl -fsSL --retry 5 --retry-all-errors "https://github.com/google/go-containerregistry/releases/download/v${GCR_TOOLS_VERSION}/go-containerregistry_Linux_x86_64.tar.gz" > go-containerregistry.tar.gz &&\
  tar -zxvf go-containerregistry.tar.gz -C /usr/local/bin/ crane && chmod +x /usr/local/bin/crane && rm go-containerregistry.tar.gz &&\
  # kubectl
  curl -fsSL --retry 5 --retry-all-errors -O "https://dl.k8s.io/release/v${KUBECTL_VERSION}/bin/linux/amd64/kubectl" && mv kubectl /usr/local/bin/kubectl && chmod +x /usr/local/bin/kubectl &&\
  # helm
  curl https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-4 | bash &&\
  helm plugin install https://github.com/databus23/helm-diff --verify=false &&\
  helm plugin install https://github.com/jkroepke/helm-secrets --verify=false &&\
  helm plugin install https://github.com/hypnoglow/helm-s3 --verify=false &&\
  helm plugin install https://github.com/aslafy-z/helm-git --verify=false &&\
  helm plugin install https://github.com/helm-unittest/helm-unittest.git --verify=false &&\
  # install ansible
  python3 -m pip install --no-cache-dir ansible molecule docker &&\
  # Ansible documentation tooling
  python3 -m pip install --no-cache-dir ansible-docsmith ansible-argument-spec-generator &&\
  # git cliff for changelog generation
  curl -fsSL --retry 5 --retry-all-errors -O "https://github.com/orhun/git-cliff/releases/download/v${GIT_CLIFF_VERSION}/git-cliff-${GIT_CLIFF_VERSION}-x86_64-unknown-linux-gnu.tar.gz" &&\
  tar -zxvf "git-cliff-${GIT_CLIFF_VERSION}-x86_64-unknown-linux-gnu.tar.gz" -C /usr/local/bin/ --strip-components=1 "git-cliff-${GIT_CLIFF_VERSION}/git-cliff" &&\
  rm "git-cliff-${GIT_CLIFF_VERSION}-x86_64-unknown-linux-gnu.tar.gz" &&\
  # clean up to slim image
  apt-get clean autoclean && apt-get autoremove --yes && rm -rf /var/lib/apt/lists/* /root/.cache

# Adding doc generation tools
COPY --from=helm-docs /usr/bin/helm-docs /usr/local/bin/helm-docs

# Add NodeJS & nvm
RUN cd ~ &&\
  curl -o- https://raw.githubusercontent.com/nvm-sh/nvm/v${NVM_VERSION}/install.sh | PROFILE="${BASH_ENV}" bash  &&\
  export NVM_DIR="$HOME/.nvm" && . "$NVM_DIR/nvm.sh" && echo node > .nvmrc && nvm install ${NODE_MAJOR_VERSION} && \
  # install changelog cli, yarn & json lint
  npm install -g conventional-changelog-cli jsonlint yarn &&\
  # nx cli
  npm add --global nx@latest &&\
  # symlink node/npm/npx and all globally installed CLIs onto PATH so they work
  # regardless of shell (sh/bash, interactive/non-interactive) or entrypoint,
  # e.g. when GitLab CI overrides the image ENTRYPOINT to run job scripts
  ln -sf "$NVM_DIR/versions/node/$(nvm version ${NODE_MAJOR_VERSION})"/bin/* /usr/local/bin/ &&\
  # clean up to slim image
  npm cache clean --force && nvm cache clear && rm -rf /root/.npm /root/.cache

# Add custom entrypoint
ADD --chown=root:root src/docker/entrypoint.sh /usr/local/bin/

# Copy Glab CLI
COPY --from=glab-cli /usr/bin/glab /usr/local/bin/glab

# Copy Glab Docs CLI
COPY --from=glab-docs /usr/bin/glab-docs /usr/local/bin/glab-docs

# Copy Helmfile CLI
COPY --from=helmfile /usr/local/bin/helmfile /usr/local/bin/helmfile

# Copy bats
COPY --from=bats-cli /usr/local/bin/bats /usr/local/bin/bats
COPY --from=bats-cli /opt/bats/libexec/bats-core /usr/local/libexec/bats-core
COPY --from=bats-cli /opt/bats/lib/bats-core /usr/local/lib/bats-core
