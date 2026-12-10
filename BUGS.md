# Bugs

## B2: HTTPS requests fail certificate verification

Fixed in 1.1.8. The image held no CA certificate: `ssl.get_default_verify_paths()` named `/etc/ssl/cert.pem` and `/etc/ssl/certs`, neither existed, and `ssl.create_default_context()` loaded 0 CA certificates, so every HTTPS request with verification failed with `CERTIFICATE_VERIFY_FAILED`. The build stage `mwaeckerlin/very-base` has the bundle, but the copy loop took only the interpreter, the standard library and its shared libraries into the final stage.

The build stage installs `ca-certificates` and copies `/etc/ssl/certs`, `/etc/ssl/cert.pem` and `/usr/share/ca-certificates` into the final stage, as `mwaeckerlin/smtp-relay` and `mwaeckerlin/php-fpm` do. OpenSSL finds them at its default paths; no environment variable is set.

Regression: `tests/tls-contract.sh`, `default_verify_paths_exist`, `default_context_loads_ca_certificates`, `public_host_verified`.

## B1: The pipeline builds the image a second time

Fixed in 1.1.7. The npm script `test:image` ran `npm run build` before `tests/image-contract.sh`. The reusable workflow builds the image in its step `build` and runs `npm test` afterwards, so the test step built the image once more. That build resolved the parent image again; when the parent had been published during the first build, the cache missed and the whole image was built a second time.

`npm test` now tests the image the build step built and does not build it again.

Regression: `tests/pipeline-contract.sh`, `test_reads_built_image`.
