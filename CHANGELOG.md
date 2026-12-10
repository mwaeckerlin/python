- 2026-12-10 **1.1.8**
    - HTTPS requests verify the server certificate: the image carries the CA certificates of `ca-certificates` at the paths OpenSSL reads by default, where before every verified request failed with `CERTIFICATE_VERIFY_FAILED`

- 2026-12-01 **1.1.7**
    - `npm test` tests the image of the build and no longer builds it once more; the second build resolved the parent images again, and when one had been published in between, the pipeline built the whole image a second time

- 2026-12-01 **1.1.6**
    - Publication diagrams show the run-specific architecture tags and explain that these staging tags remain in the registry. Runtime tags keep their existing names.

- 2026-12-01 **1.1.5**
    - A push never cancels a run that a person started by hand

- 2026-12-01 **1.1.4**
    - A push cancels the running pipeline of an earlier commit of the same branch

- 2026-12-01 **1.1.3**
    - Documentation separates runtime usage from development and distinguishes earlier size measurements from current builds

- 2026-11-30 **1.1.2**
    - The architecture of the image is documented, with diagrams
    - The build and test commands of the README can be pasted into a terminal as they stand

- 2026-09-26 **1.1.1**
    - The image is published for amd64 and arm64 under one tag, built and published automatically on every change and every week
    - Image build no longer emits warnings (modernized instruction format)

- 2026-07-16 **1.1.0**
    - The shipped image is now automatically verified to contain no shell and no scripting language besides Python — an attacker who reaches code execution in the container finds no tool to pivot with

- 2026-03-27 **1.0.0**
    - `python` is the entrypoint, so a derived image names only its script with `CMD`; `main.py` in `/app` runs by default
    - The image contains Python and every shared library its standard modules need, and runs as the unprivileged user in `/app`
