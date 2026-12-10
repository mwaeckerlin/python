# Architecture of mwaeckerlin/python

- **Reader:** maintainers of this repository and authors of Python application images built on it
- **Content:** the headless Python runtime base, as built

## 1. Introduction and Goals

### 1.1 Requirements Overview

A Python image author builds the application in `mwaeckerlin/python-build` and copies the application and installed packages into a final stage on this image. The default command runs `python main.py` as `somebody` in `/app`. A derived image selects another script with `CMD`. This runtime contains no shell, package manager or pip, and is published for amd64 and arm64 on the [image registry](#image-registry). [FEATURES.md](FEATURES.md) lists the supported behaviour.

### 1.2 Quality Goals

1. **Headless:** the image contains Python and its runtime dependencies, with no shell or package manager.
2. **Complete standard library:** every standard module that loads a shared library finds it, and `ssl` finds the CA certificates.
3. **Unprivileged:** the application runs as `somebody` in `/app`.

### 1.3 Stakeholders

- **Image author:** writes the final stage of his application on this image.
- **Operator:** runs the application and cannot open a shell in it.

## 2. Architecture Constraints

### 2.1 Technical Constraints

- The build stage is `mwaeckerlin/very-base`, the final stage `mwaeckerlin/scratch`; Python comes as the package `python3` of the [base distribution](#base-distribution).
- `PATH` is empty: the image holds no command to look up.
- No version is written into the Dockerfile; `/usr/lib/python*` takes the version the package installs.

### 2.2 Organisational Constraints

- The image is built and published by the reusable workflow of `mwaeckerlin/scratch` on the [CI service](#ci-service).

## 3. Context and Scope

### 3.1 Business Context

Application images select this runtime base in their final `FROM`. Their code and installed packages remain in their own repositories.

### 3.2 Technical Context

The build reads the package archive of the [base distribution](#base-distribution) through `mwaeckerlin/very-base` and the image `mwaeckerlin/scratch`.

## 4. Solution Strategy

The build stage installs `python3` and `ca-certificates`, then copies `/usr/bin/python`, `/usr/lib/python*`, the CA certificates in `/etc/ssl/certs`, `/etc/ssl/cert.pem` and `/usr/share/ca-certificates`, and every library that `ldd` names for `python` and for each `.so` file of the standard library into `/tmp/root`, with their directories. The final stage copies `/tmp/root` onto `mwaeckerlin/scratch`, which brings the users and switches to `somebody`.

## 5. Building Block View

### 5.1 Whitebox Overall System

![Building blocks](building-blocks.svg)

<details>
<summary>PlantUML source</summary>

```plantuml
@startuml building-blocks
left to right direction
package "mwaeckerlin" {
  [mwaeckerlin/very-base] as verybase
  [mwaeckerlin/scratch] as scratch
  package "Image mwaeckerlin/python" {
    [stage build] as build
    [final stage] as final
  }
}
package "Base distribution" [[#base-distribution]] {
  [package python3] as pkg
  [package ca-certificates] as ca
}
package "Image registry" [[#image-registry]] {
  [image tags] as tags
}
verybase --> build : FROM
pkg --> build : $PKG_INSTALL python3
ca --> build : $PKG_INSTALL ca-certificates
scratch --> final : FROM
build --> final : /tmp/root
final --> tags : published by the workflow
@enduml
```

</details>

### 5.2 Content of the Final Stage

| Path | Content |
| --- | --- |
| `/usr/bin/python` | the interpreter, entrypoint of the image |
| `/usr/lib/python*` | the standard library with its compiled modules |
| the libraries `ldd` names | OpenSSL, SQLite, zlib, libffi and every other library the interpreter and the modules load |
| `/etc/ssl/cert.pem`, `/etc/ssl/certs`, `/usr/share/ca-certificates` | the CA certificates of `ca-certificates`, at the CA file and CA directory OpenSSL reads by default |
| `/etc/passwd`, `/etc/group`, `/home/somebody`, `/home/coder` | the users of `mwaeckerlin/scratch` |

| Setting | Value |
| --- | --- |
| `ENTRYPOINT` | `["/usr/bin/python"]` |
| `CMD` | `["main.py"]` |
| `PATH` | empty |
| `USER`, `WORKDIR` | `somebody`, `/app` |

## 6. Runtime View

### 6.1 Start of an Application Container

1. Docker starts `/usr/bin/python` with the `CMD` of the derived image, by default `main.py`, in `/app`.
2. `python` loads its modules from `/usr/lib/python*` and the packages from `~/.local/lib` of `somebody`, where the README of `mwaeckerlin/python-build` copies them.

## 7. Deployment View

### 7.1 Publishing Infrastructure

Architecture tags include the GitHub run ID: `latest-run<run-id>-amd64` and `latest-run<run-id>-arm64`. Other image variants use the same pattern. These staging tags remain in the registry after publication; the published runtime tags keep their existing names.

![Deployment](deployment.svg)

<details>
<summary>PlantUML source</summary>

```plantuml
@startuml deployment
left to right direction
node "CI service" [[#ci-service]] {
  node "runner ubuntu-24.04" as amd
  node "runner ubuntu-24.04-arm" as arm
  node "runner deploy" as join
}
node "Image registry" [[#image-registry]] {
  artifact "latest-run<run-id>-amd64" as ta
  artifact "latest-run<run-id>-arm64" as tr
  artifact "latest, YYYYMMDD, version" as all
}
amd --> ta : push
arm --> tr : push
join --> all : join architectures
@enduml
```

</details>

Each runner builds the image natively, runs `npm test` and pushes its architecture tag; the deploy job joins both under every tag once both are green.

## 8. Cross-cutting Concepts

### 8.1 Headless Final Stage

The final stage receives files only through `COPY --from=build`; no `RUN` executes in it, because it has nothing to run a command with.

## 9. Architecture Decisions

### 9.1 Library List from ldd

The libraries are read with `ldd` from the interpreter and every `.so` file at build time, so a module that loads a new library brings it without a change to the Dockerfile.

## 10. Quality Requirements

### 10.1 Quality Scenarios

| Scenario | Measure |
| --- | --- |
| An additional interpreter is started | `tests/image-contract.sh`: no `sh`, `bash`, `busybox`, `perl` |
| A script uses the native modules | `tests/config-contract.sh`: `ssl`, `sqlite3`, `hashlib`, `zlib` and `ctypes` import, an SQLite database opens |
| An application starts without `CMD` | `tests/config-contract.sh`: `main.py` runs as `somebody` in `/app` |
| An application names another script | `tests/config-contract.sh`: `CMD ["other.py"]` runs |
| An application requests an HTTPS server | `tests/tls-contract.sh`: the default context loads the CA certificates, a public host is verified, a certificate of an unknown CA is rejected |

## 11. Risks and Technical Debt

### 11.1 Modules outside the Standard Library

A package that loads a shared library the standard library does not need brings it only when the build image collects it with `$ADD_MODULES`; a package copied without that fails at import in the final stage.

## 12. Glossary

### 12.1 Terms

| Term | Definition |
| --- | --- |
| <a id="headless"></a>Headless | an image without shell, package manager or scripting language besides the application's own interpreter |
| <a id="final-stage"></a>Final stage | the last `FROM` of a multi-stage Dockerfile, the image that is published |

### 12.2 External Functions

| Logical designation | Description | Company in the UK | Company in Switzerland |
| --- | --- | --- | --- |
| <a id="base-distribution"></a>Base distribution | Linux distribution on musl whose package `python3` the image carries, Alpine Linux | Alpine Linux project (community) | Alpine Linux project (community) |
| <a id="image-registry"></a>Image registry | stores and serves the published images, Docker Hub | Docker, Inc. (USA) | Docker, Inc. (USA) |
| <a id="ci-service"></a>CI service | runs the workflow on native amd64 and arm64 runners, GitHub Actions | GitHub, Inc. (USA) | GitHub, Inc. (USA) |
