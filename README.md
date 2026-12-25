# dev-buildbox

[![Build](https://github.com/CloudTooling/dev-buildbox/actions/workflows/build.yml/badge.svg)](https://github.com/CloudTooling/dev-buildbox/actions/workflows/build.yml)
[![Docker Pulls](https://img.shields.io/docker/pulls/cloudtooling/dev-buildbox)](https://hub.docker.com/r/cloudtooling/dev-buildbox)

Buildbox image for common dev use case

Tools installed:

* Java
  * JDK 17, 21 & 25 (Default JDK 17)
  * Maven
* NodeJS, NVM, yarn, npm
* git, [git-secret](https://git-secret.io/)
* [glab CLI](https://docs.gitlab.com/cli/)
* [Glab Docs CLI](https://github.com/m13tLabs/glab-docs)
* changelog-cli & git cliff
* kubectl, helm, helmfile, helmdocs
* ansible (including [ansible-docsmith](https://github.com/foundata/ansible-docsmith)), docker, shellcheck, yamllint
* jq, yq


## Usage in GitLab CI

```yaml
default:
  image: cloudtooling/dev-buildbox:1.14.2
```

### Switching the JDK version

JDK 17, 21 and 25 are installed side by side. The default is JDK 17. Each one has its own environment variable:

| Variable        | Path                      |
|-----------------|---------------------------|
| `JAVA_17_HOME`  | `/opt/java/openjdk17`     |
| `JAVA_21_HOME`  | `/opt/java/openjdk21`     |
| `JAVA_25_HOME`  | `/opt/java/openjdk25`     |
| `JAVA_HOME`     | defaults to `JAVA_17_HOME` |

To switch, point `JAVA_HOME` at the wanted JDK. Also put its `bin` directory first on the `PATH`, so that a plain `java` call uses the same JDK as Maven.

```yaml
build-java21:
  image: cloudtooling/dev-buildbox:1.14.2
  variables:
    JAVA_HOME: /opt/java/openjdk21
  script:
    - export PATH="$JAVA_HOME/bin:$PATH"
    - java -version
    - mvn -B verify
```

Locally with Docker:

```bash
docker run --rm -e JAVA_HOME=/opt/java/openjdk25 cloudtooling/dev-buildbox:1.14.2 \
  bash -c 'export PATH="$JAVA_HOME/bin:$PATH"; java -version'
```

### Switching the NodeJS version

NodeJS is installed with [nvm](https://github.com/nvm-sh/nvm) and one default version is preinstalled and linked into `/usr/local/bin`. There is no environment variable for selecting a different version. Install and select the wanted version with nvm inside the job instead. `nvm` is a shell function, so load it first:

```yaml
build-node22:
  image: cloudtooling/dev-buildbox:1.14.2
  script:
    - . "$HOME/.nvm/nvm.sh"
    - nvm install 22
    - nvm use 22
    - node --version
    - yarn install --frozen-lockfile
    - yarn build
```

To pick the version from a variable, for example per matrix entry, use `nvm install "$NODE_VERSION"`:

```yaml
test:
  image: cloudtooling/dev-buildbox:1.14.2
  parallel:
    matrix:
      - JAVA_VERSION: ["17", "21", "25"]
        NODE_VERSION: ["22", "24"]
  script:
    - export JAVA_HOME="/opt/java/openjdk${JAVA_VERSION}"
    - export PATH="$JAVA_HOME/bin:$PATH"
    - . "$HOME/.nvm/nvm.sh"
    - nvm install "$NODE_VERSION" && nvm use "$NODE_VERSION"
    - java -version && node --version
    - mvn -B verify
```

Note: `nvm install` downloads the version at job runtime, so the job needs internet access.
