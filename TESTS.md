# Tests

Register of all tests, sorted by the [FEATURES.md](FEATURES.md) number each test covers. `npm test` runs everything; the guard `tests/docs-contract.sh` fails when a feature has no test entry here.

## e2e

- **F1** `tests/tls-contract.sh` › local_server_trusted_with_its_ca — a child image of the image requests a local HTTPS server whose certificate the test CA signed, with that CA named, and receives `200`; the server is reachable, so a failure in the next case comes from verification.
- **F1** `tests/tls-contract.sh` › untrusted_certificate_rejected — the same request with the default store fails with a certificate verification error (bad case: verification is never switched off).
- **F1** `tests/tls-contract.sh` › public_host_verified — a request to `https://github.com/` with the default verification succeeds; a missing network fails the test and says so (regression B2).

## Image contract

- **F1** `tests/image-contract.sh` › no sh, no bash, no busybox, no perl — the image is headless.
- **F1** `tests/config-contract.sh` › shared_libraries_present — a script imports `ssl`, `sqlite3`, `hashlib`, `zlib` and `ctypes` and opens an SQLite database.
- **F1** `tests/tls-contract.sh` › default_verify_paths_exist, default_context_loads_ca_certificates — without network, `ssl.get_default_verify_paths()` names a CA file and a CA directory that exist, and `ssl.create_default_context()` loads more than 0 CA certificates (regression B2).
- **F2** `tests/config-contract.sh` › default_main_py_runs, cmd_override_runs — `main.py` runs without any `CMD`, and `CMD ["other.py"]` runs the other script.
- **F3** `tests/config-contract.sh` › runs_as_somebody, workdir_app — the script runs as `somebody` in `/app`.

## Workflow contract

- **F4** `tests/pipeline-contract.sh` › test_reads_built_image — no npm script named `test` or `test:*`, no pre or post script and no script they call with `npm run` builds an image, so the test step of the pipeline tests the image of its build step (regression: `npm run build` inside `test:image` built the image a second time and resolved its parent images again).
- **F4** `tests/workflow-contract.sh` of `mwaeckerlin/scratch` — the reusable workflow selects exactly the images a repository publishes; this repository calls it from `.github/workflows/docker.yml`.
