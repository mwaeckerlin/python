#!/usr/bin/env bash
# TLS contract: Python verifies HTTPS certificates with the CA bundle of the image.
#
# A child image is built FROM the image with three scripts in `/app`:
#   store.py  reports the default verify paths and the CA certificates the
#             default context loads; it runs without network.
#   server.py serves HTTPS with a certificate of a CA this test generates.
#   fetch.py  requests a URL with the default verification, or with a named
#             CA file, and prints `ok`, `verify-failed` or `error`.
# The local server checks that verification is active: the request fails on a
# certificate the default store does not trust, and succeeds when the test CA is
# named. The request to a public host checks that the default store trusts the
# public CAs; it needs network, and a missing network fails the test.
#
# Usage: tests/tls-contract.sh IMAGE

set -uo pipefail

IMAGE="${1:?usage: tests/tls-contract.sh IMAGE}"
PUBLIC_URL="https://github.com/"
NAME="${IMAGE%%:*}"
NAME="${NAME//\//-}-tls-contract"
CHILD="${NAME}-child"
SERVER="${NAME}-server"
NETWORK="${NAME}-network"
CONTEXT=$(mktemp -d)
_cleanup() {
    docker rm -f "${SERVER}" > /dev/null 2>&1
    docker network rm "${NETWORK}" > /dev/null 2>&1
    docker image rm -f "${CHILD}" > /dev/null 2>&1
    rm -rf "${CONTEXT}"
}
trap _cleanup EXIT

PASS=0
FAIL=0
declare -a FAILED_NAMES

_pass() { PASS=$((PASS + 1)); echo "  PASS  $1"; }
_fail() { FAIL=$((FAIL + 1)); FAILED_NAMES+=("$1"); echo "  FAIL  $1: $2"; }

_certificates() {
    cat > "${CONTEXT}/tls.cnf" <<'EOF'
[req]
distinguished_name = dn
prompt = no
[dn]
CN = tls-contract
[ca]
basicConstraints = critical,CA:TRUE
keyUsage = critical,keyCertSign,cRLSign
subjectKeyIdentifier = hash
[server]
basicConstraints = critical,CA:FALSE
keyUsage = critical,digitalSignature
extendedKeyUsage = serverAuth
subjectAltName = DNS:tls-server
subjectKeyIdentifier = hash
authorityKeyIdentifier = keyid
EOF
    openssl req -x509 -config "${CONTEXT}/tls.cnf" -extensions ca -subj /CN=tls-contract-ca \
        -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes \
        -keyout "${CONTEXT}/ca.key" -out "${CONTEXT}/ca.pem" -days 2 \
    && openssl req -new -config "${CONTEXT}/tls.cnf" -subj /CN=tls-server \
        -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes \
        -keyout "${CONTEXT}/server.key" -out "${CONTEXT}/server.csr" \
    && openssl x509 -req -in "${CONTEXT}/server.csr" -CA "${CONTEXT}/ca.pem" -CAkey "${CONTEXT}/ca.key" \
        -set_serial 2 -days 2 -extfile "${CONTEXT}/tls.cnf" -extensions server -out "${CONTEXT}/server.pem"
}

_scripts() {
    cat > "${CONTEXT}/store.py" <<'EOF'
import json, os, ssl
paths = ssl.get_default_verify_paths()
print(json.dumps({
    'x509_ca': ssl.create_default_context().cert_store_stats()['x509_ca'],
    'cafile': paths.openssl_cafile, 'cafile_exists': os.path.isfile(paths.openssl_cafile),
    'capath': paths.openssl_capath, 'capath_exists': os.path.isdir(paths.openssl_capath),
}))
EOF
    cat > "${CONTEXT}/server.py" <<'EOF'
import http.server, ssl

class Handler(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        self.send_response(200)
        self.end_headers()
        self.wfile.write(b'ok')

context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
context.load_cert_chain('server.pem', 'server.key')
server = http.server.HTTPServer(('', 8443), Handler)
server.socket = context.wrap_socket(server.socket, server_side=True)
server.serve_forever()
EOF
    cat > "${CONTEXT}/fetch.py" <<'EOF'
import ssl, sys, time, urllib.error, urllib.request

url, cafile = sys.argv[1], (sys.argv[2] if len(sys.argv) > 2 else None)
context = ssl.create_default_context(cafile=cafile)
# the local server needs a moment to listen; a refused connection is retried for at most 20s
for attempt in range(40):
    try:
        with urllib.request.urlopen(url, timeout=30, context=context) as response:
            print('ok', response.status)
        break
    except urllib.error.URLError as error:
        if isinstance(error.reason, ssl.SSLCertVerificationError):
            print('verify-failed', error.reason.verify_message)
            break
        if isinstance(error.reason, ConnectionRefusedError) and attempt < 39:
            time.sleep(0.5)
            continue
        print('error', type(error.reason).__name__, error.reason)
        break
EOF
    printf 'FROM %s\nCOPY --chmod=644 store.py server.py fetch.py ca.pem server.pem server.key /app/\n' "${IMAGE}" > "${CONTEXT}/Dockerfile"
}

echo "==> TLS contract: certificate verification"

if ! docker image inspect "${IMAGE}" > /dev/null 2>&1; then
    _fail "${IMAGE}_image_exists" "image not built — run 'npm run build' first"
elif ! _certificates > "${CONTEXT}/openssl.log" 2>&1; then
    _fail "test_certificates" "openssl cannot create the test CA: $(< "${CONTEXT}/openssl.log")"
elif ! _scripts || ! docker build --quiet -t "${CHILD}" "${CONTEXT}" > /dev/null 2>&1; then
    _fail "child_image_builds" "child image does not build"
else
    OUT=$(docker run --rm --pull=never --network none "${CHILD}" store.py 2>&1)
    if [[ "${OUT}" == *'"cafile_exists": true'* && "${OUT}" == *'"capath_exists": true'* ]]; then
        _pass "default_verify_paths_exist"
    else
        _fail "default_verify_paths_exist" "${OUT}"
    fi
    if [[ "${OUT}" =~ \"x509_ca\":\ ([0-9]+) ]] && (( BASH_REMATCH[1] > 0 )); then
        _pass "default_context_loads_ca_certificates"
    else
        _fail "default_context_loads_ca_certificates" "${OUT}"
    fi

    if docker network create "${NETWORK}" > /dev/null 2>&1 \
        && docker run -d --pull=never --name "${SERVER}" --network "${NETWORK}" --network-alias tls-server "${CHILD}" server.py > /dev/null 2>&1; then
        OUT=$(docker run --rm --pull=never --network "${NETWORK}" "${CHILD}" fetch.py https://tls-server:8443/ ca.pem 2>&1)
        if [[ "${OUT}" == 'ok 200' ]]; then _pass "local_server_trusted_with_its_ca"; else _fail "local_server_trusted_with_its_ca" "${OUT}"; fi
        OUT=$(docker run --rm --pull=never --network "${NETWORK}" "${CHILD}" fetch.py https://tls-server:8443/ 2>&1)
        if [[ "${OUT}" == 'verify-failed '* ]]; then _pass "untrusted_certificate_rejected"; else _fail "untrusted_certificate_rejected" "${OUT}"; fi
    else
        _fail "local_server_trusted_with_its_ca" "the TLS server container does not start"
        _fail "untrusted_certificate_rejected" "the TLS server container does not start"
    fi

    OUT=$(docker run --rm --pull=never "${CHILD}" fetch.py "${PUBLIC_URL}" 2>&1)
    if [[ "${OUT}" == 'ok '* ]]; then
        _pass "public_host_verified"
    elif [[ "${OUT}" == 'verify-failed '* ]]; then
        _fail "public_host_verified" "${PUBLIC_URL}: ${OUT}"
    else
        _fail "public_host_verified" "${PUBLIC_URL} not reached, the test environment has no network: ${OUT}"
    fi
fi

echo ""
echo "==> TLS contract results: ${PASS} passed, ${FAIL} failed"
if [[ ${FAIL} -gt 0 ]]; then
    echo "==> Failed contracts: ${FAILED_NAMES[*]}"
    exit 1
fi
