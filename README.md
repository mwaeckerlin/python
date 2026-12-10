# Python runtime

**Run Python applications with their libraries and an unprivileged user.**

`mwaeckerlin/python` is a production runtime base for the final stage of a multi-stage build. It contains Python, its direct dependencies and the CA certificates of `ca-certificates`, with no shell, package manager or pip. HTTPS requests verify the server certificate without any setting. Applications run as `somebody` in `/app`. The image is published for `linux/amd64` and `linux/arm64`.

## Image authors

Build the application and install its dependencies in [mwaeckerlin/python-build](https://github.com/mwaeckerlin/python-build), then copy the required output into a final stage on this image.

### Entry point

`python` is the entrypoint and `main.py` in `/app` runs by default. Another script is named with `CMD`:

```Dockerfile
FROM mwaeckerlin/python
COPY --from=build /app /app
CMD ["other.py"]
```

### Image size

An earlier comparison measured this image at about 51MB and the official Python image at 925MB. Current sizes depend on the selected build and architecture.

## Development

```bash
npm run build
npm test
```

`npm test` does not build the image itself; it tests the image of the last `npm run build`. It checks the feature register ([FEATURES.md](FEATURES.md), [TESTS.md](TESTS.md)), the pipeline contract, the headless image contract, runs a small script in a child image, and checks HTTPS certificate verification against a local server and against `https://github.com/`, which needs network; it creates the certificates of the local server with `openssl` on the host. The architecture is described in [ARCHITECTURE.md](ARCHITECTURE.md). The image is built and published by the reusable workflow of [mwaeckerlin/scratch](https://github.com/mwaeckerlin/scratch#publishing-on-docker-hub).
