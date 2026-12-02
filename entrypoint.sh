#!/bin/sh
# One-click init and privilege drop for OpenCloud on Unraid.
#
# Runs as root (see `USER root` in the Dockerfile) so it can, in order:
#   1. create the config and data dirs and heal their ownership for the target user
#   2. run `opencloud init` once as that user (writes the config on first boot)
#   3. drop to PUID:PGID via gosu and exec `opencloud server`
#
# PUID/PGID default to Unraid's nobody:users (99:100). The OpenCloud env vars
# (IDM_ADMIN_PASSWORD, OC_URL, OC_INSECURE, OC_LOG_LEVEL, PROXY_TLS,
# IDM_CREATE_DEMO_USERS, ...) are preserved across the gosu drop and read by
# OpenCloud itself; init consumes IDM_ADMIN_PASSWORD on the first run.
set -eu

PUID="${PUID:-99}"
PGID="${PGID:-100}"
CONFIG_DIR="/etc/opencloud"
DATA_DIR="/var/lib/opencloud"
SENTINEL="${DATA_DIR}/.uid-heal"

# The template's Files path mounts here. It takes the user files out of Data, so
# Data, which holds the message bus and writes to disk all the time, can stay on
# a pool while the files go to an array disk.
FILES_DIR="/files"
if [ -z "${STORAGE_USERS_POSIX_ROOT:-}" ] && grep -q " ${FILES_DIR} " /proc/self/mountinfo; then
    export STORAGE_USERS_POSIX_ROOT="${FILES_DIR}"
fi

# A /mnt/user path reaches the container through Unraid's FUSE layer unless the
# share is exclusive. A large sync through Data or Files can hang that layer, and
# every container with a /mnt/user path hangs with it (issue #31).
mount_fs() {
    awk -v mp="$1" '$5 == mp { for (i = 7; i <= NF; i++) if ($i == "-") { print $(i + 1); exit } }' /proc/self/mountinfo
}
if [ "$(mount_fs "${DATA_DIR}")" = "fuse.shfs" ]; then
    echo "[entrypoint] WARNING: Data goes through Unraid's share layer (shfs), which a large sync can hang until the server is rebooted; set Data to the pool itself, for example /mnt/cache/appdata/opencloud/data, see \"Large-folder sync\" under Troubleshooting in the guide"
fi
if [ "$(mount_fs "${FILES_DIR}")" = "fuse.shfs" ]; then
    echo "[entrypoint] WARNING: Files goes through Unraid's share layer (shfs), which a large sync can hang until the server is rebooted; set Files to a single disk, for example /mnt/disk1/opencloud/files, see \"Files in a separate folder\" in the guide"
fi

if [ "$(id -u)" = "0" ]; then
    # Prefix for the commands that run as the target user.
    DROP="gosu ${PUID}:${PGID}"

    # On a fresh Unraid install the bind mounts arrive root-owned. Create them if
    # missing and hand them to the target user.
    mkdir -p "${CONFIG_DIR}" "${DATA_DIR}"

    # chown -R without the lost+found that mke2fs puts at the root of a fresh
    # ext4 volume. On a Proxmox mount point it belongs to the host's root, and an
    # unprivileged LXC can neither read nor chown it. Anything else that fails
    # still stops the container. -h changes a symlink, never what it points to.
    chown_tree() {
        find "$1" -path "$1/lost+found" -prune -o -exec chown -h "${PUID}:${PGID}" {} +
    }

    # The config dir is small (a few YAML files and secrets), so a recursive
    # chown on every boot is cheap.
    chown_tree "${CONFIG_DIR}"

    # The data dir can grow huge (all user blobs live under it), so it is not
    # chowned recursively on every boot. The server runs as the target user and
    # creates files with the right owner; a recursive pass is only needed to
    # repair a tree written earlier as root, or after a PUID/PGID change. A
    # sentinel records the last-healed owner so that pass runs once per PUID:PGID.
    chown "${PUID}:${PGID}" "${DATA_DIR}"          # top level only
    want="${PUID}:${PGID}"
    if [ ! -f "${SENTINEL}" ] || [ "$(cat "${SENTINEL}" 2>/dev/null)" != "${want}" ]; then
        echo "[entrypoint] healing ownership of ${DATA_DIR} -> ${want} (first run or PUID/PGID change)"
        chown_tree "${DATA_DIR}"
        printf '%s' "${want}" > "${SENTINEL}"
        chown "${PUID}:${PGID}" "${SENTINEL}"
    fi
    # NATS (the internal message bus) is small and has to stay writable by the
    # user even if it first appears after the one-time heal.
    if [ -d "${DATA_DIR}/nats" ]; then
        chown -R "${PUID}:${PGID}" "${DATA_DIR}/nats"
    fi
    # The storage service refuses a root it cannot write to and takes the whole
    # server down with it. The files below stay as they are: they can be
    # terabytes, and OpenCloud writes new ones as the target user.
    if [ -n "${STORAGE_USERS_POSIX_ROOT:-}" ]; then
        mkdir -p "${STORAGE_USERS_POSIX_ROOT}"
        chown "${PUID}:${PGID}" "${STORAGE_USERS_POSIX_ROOT}"
    fi
else
    echo "[entrypoint] not running as root (uid $(id -u)), skipping permission heal"
    DROP=""
fi

# HOME must be writable by the target user for a few Go libraries; point it at the
# data volume instead of the image's /root.
export HOME="${DATA_DIR}"

# OC_URL is both the public URL clients use and the built-in IDP's OIDC issuer,
# so it has to be a valid https URL. Unraid substitutes its [IP]/[PORT] tokens
# only in the template's WebUI field, not in env vars, so a default like
# https://[IP]:[PORT:9200] arrives here verbatim and crashes the reva gateway
# ("invalid IP-literal"). If OC_URL is empty or still a placeholder, derive one
# from the container's own IP so the server boots instead of crash-looping.
# Logins from every client need OC_URL set to the real server or reverse-proxy
# address.
case "${OC_URL:-}" in
    ""|*"["*|*YOUR-SERVER-IP*)
        _ip="$(hostname -i 2>/dev/null | awk '{print $1}')"
        [ -z "${_ip}" ] && _ip="$(hostname -I 2>/dev/null | awk '{print $1}')"
        [ -z "${_ip}" ] && _ip="localhost"
        OC_URL="https://${_ip}:9200"
        echo "[entrypoint] WARNING: OC_URL was unset or still a placeholder -> using ${OC_URL}."
        echo "[entrypoint]          Set the 'Public URL' to your real server address (or reverse-proxy URL) so client logins work everywhere."
        ;;
esac
export OC_URL
# Direct-install defaults: OpenCloud serves its own (self-signed) HTTPS on 9200 and
# tolerates that cert on its internal self-calls. A reverse-proxy setup overrides
# both of these to false in the template.
export OC_INSECURE="${OC_INSECURE:-true}"
export PROXY_TLS="${PROXY_TLS:-true}"

# Optional web office (WOPI). OFFICE selects a browser document editor: off
# (default), collabora, onlyoffice or euro-office. The document server runs as its
# own container (Collabora CODE, or an OnlyOffice/Euro Office Document Server);
# this only turns on OpenCloud's built-in 'collaboration' (WOPI) service and
# points it at that server. OFFICE_SERVER_URL is that container's address on the
# network, OFFICE_WOPI_SECRET a shared secret. Values checked against
# opencloud-compose weboffice/collabora.yml and weboffice/euro-office.yml. Euro
# Office is an ONLYOFFICE fork, so it is driven as the "OnlyOffice" product with
# its own display name.
_office="$(printf '%s' "${OFFICE:-off}" | tr '[:upper:]' '[:lower:]')"

# OpenCloud reads extra proxy routes from proxy.yaml in the config dir, and the
# wrapper writes that file for Euro Office and the branding app. Only a regular
# file whose first line starts with the marker is ours to rewrite or remove,
# also after an editor on Windows saved it with CRLF or a BOM. A symlink always
# counts as the user's own, so nothing is written through it.
PROXY_FILE="${CONFIG_DIR}/proxy.yaml"
PROXY_MARKER="# managed by the opencloud Unraid wrapper"
_own_proxy="false"
if [ -L "${PROXY_FILE}" ]; then
    _own_proxy="true"
elif [ -f "${PROXY_FILE}" ]; then
    case "$(head -n 1 "${PROXY_FILE}" | tr -d '\r\357\273\277')" in
        "${PROXY_MARKER}"*) ;;
        *) _own_proxy="true" ;;
    esac
fi
_proxy_routes=""
_oc_csp=""

case "${_office}" in
    collabora)                 _oc_app_name="CollaboraOnline"; _oc_app_product="Collabora" ;;
    onlyoffice)                _oc_app_name="OnlyOffice";      _oc_app_product="OnlyOffice" ;;
    euro-office|eurooffice)    _oc_app_name="Euro-Office";     _oc_app_product="OnlyOffice" ;;
    *)                         _oc_app_name="" ;;
esac
if [ -n "${_oc_app_name}" ] && [ -n "${OFFICE_SERVER_URL:-}" ]; then
    # append 'collaboration' to the supervised services, preserving any user value
    export OC_ADD_RUN_SERVICES="${OC_ADD_RUN_SERVICES:+${OC_ADD_RUN_SERVICES},}collaboration"
    export COLLABORATION_APP_NAME="${_oc_app_name}"
    export COLLABORATION_APP_PRODUCT="${_oc_app_product}"
    export COLLABORATION_WOPI_SRC="${OC_URL}"
    [ -n "${OFFICE_WOPI_SECRET:-}" ] && export COLLABORATION_WOPI_SECRET="${OFFICE_WOPI_SECRET}"
    # OnlyOffice and Euro Office reject every document with "document security
    # token is not correctly formed" unless the WOPI secret here matches the doc
    # server's own JWT secret exactly.
    if [ "${_oc_app_product}" = "OnlyOffice" ] && [ -z "${OFFICE_WOPI_SECRET:-}" ]; then
        echo "[entrypoint] WARNING: OFFICE=${OFFICE} but OFFICE_WOPI_SECRET is empty; documents will fail with 'document security token is not correctly formed' unless it exactly matches the document server's JWT secret"
    fi
    # Reduce OFFICE_SERVER_URL to scheme://host[:port], dropping any path or
    # query, with parameter expansion rather than a sed dialect.
    _oc_office_rest="${OFFICE_SERVER_URL#*://}"
    _oc_office_origin="${OFFICE_SERVER_URL%%://*}://${_oc_office_rest%%/*}"
    if [ "${_oc_app_name}" = "Euro-Office" ] && [ "${_own_proxy}" = "false" ]; then
        # The editor runs under OpenCloud's own address at /euro-office/, so the
        # browser never meets a second origin: an http server causes no mixed
        # content and there is no second certificate to accept. The Euro Office
        # image strips the prefix. /sdkjs/ is routed as well because the editor
        # page loads one script through a fixed run of ../ that climbs out of it.
        export COLLABORATION_APP_ADDR="${OC_URL%/}/euro-office"
        _proxy_routes="${_proxy_routes}
      - endpoint: /euro-office/
        backend: ${_oc_office_origin}
        unprotected: true
        skip_x_access_token: true
        additional_headers:
          X-Forwarded-Prefix: /euro-office
          X-Forwarded-Proto: https
      - endpoint: /sdkjs/
        backend: ${_oc_office_origin}
        unprotected: true
        skip_x_access_token: true"
        case "${OFFICE_SERVER_URL}" in
            https://*) export PROXY_INSECURE_BACKENDS="${PROXY_INSECURE_BACKENDS:-true}" ;;
        esac
        # The editor compiles code at runtime and starts web workers, both of
        # which OpenCloud's own policy forbids.
        _oc_csp="directives:
  script-src:
    - \"'unsafe-eval'\"
  worker-src:
    - \"'self'\"
    - \"blob:\"
  font-src:
    - \"data:\""
        _oc_office_where="${COLLABORATION_APP_ADDR} (proxied to ${_oc_office_origin})"
    else
        if [ "${_oc_app_name}" = "Euro-Office" ]; then
            echo "[entrypoint] NOTE: your own ${PROXY_FILE} stays untouched, so the browser reaches Euro Office directly at ${OFFICE_SERVER_URL} and that address has to be https"
        fi
        export COLLABORATION_APP_ADDR="${OFFICE_SERVER_URL}"
        # A browser refuses to load an http editor into an https page. The
        # editor area just stays blank and neither container logs anything, so
        # this line is the only hint there is.
        case "${OC_URL}" in
            https://*)
                case "${OFFICE_SERVER_URL}" in
                    http://*) echo "[entrypoint] WARNING: OFFICE_SERVER_URL is http but OpenCloud runs on https; browsers block the editor as mixed content and documents open blank. Use the document server's https address instead" ;;
                esac
                ;;
        esac
        # Registering a WOPI app does not add its origin to OpenCloud's own
        # Content-Security-Policy, so the browser would block the editor iframe
        # (junkerderprovinz/unraid-apps#7). opencloud-compose wires the same
        # origin into both places by hand.
        _oc_csp="directives:
  frame-src:
    - '${_oc_office_origin}/'
  img-src:
    - '${_oc_office_origin}/'"
        _oc_office_where="${OFFICE_SERVER_URL}"
    fi
    # tolerate self-signed certs on the doc server and the internal data gateway (LAN default)
    export COLLABORATION_APP_INSECURE="${COLLABORATION_APP_INSECURE:-true}"
    export COLLABORATION_CS3API_DATAGATEWAY_INSECURE="${COLLABORATION_CS3API_DATAGATEWAY_INSECURE:-true}"
    # OnlyOffice signs with its own JWT rather than Collabora-style proof keys
    [ "${_oc_app_product}" = "OnlyOffice" ] && export COLLABORATION_APP_PROOF_DISABLE="${COLLABORATION_APP_PROOF_DISABLE:-true}"
    # register the collaboration app as the secure-view/edit handler and expose the
    # secure-view role (exact default role set incl. secure-view, from opencloud-compose)
    export FRONTEND_APP_HANDLER_SECURE_VIEW_APP_ADDR="eu.opencloud.api.collaboration"
    export GRAPH_AVAILABLE_ROLES="${GRAPH_AVAILABLE_ROLES:-b1e2218d-eef8-4d4c-b82d-0f1a1b48f3b5,a8d5fe5e-96e3-418d-825b-534dbdf22b99,fb6c3e19-e378-47e5-b277-9732f9de6e21,58c63c02-1d89-4572-916a-870abc5a1b7d,2d00ce52-1fc2-4dbc-8b95-a73b73395f5a,1c996275-f1c9-4e71-abdf-a42f6495e960,312c0871-5ef7-4b3a-85b6-0e4074c64049,aa97fe03-7980-45ac-9e50-b325749fd7e6}"
    echo "[entrypoint] web-office enabled: ${_oc_app_name} at ${_oc_office_where} (collaboration service on)"
elif [ -n "${_oc_app_name}" ]; then
    echo "[entrypoint] OFFICE=${OFFICE} set but OFFICE_SERVER_URL is empty -> web-office not enabled"
fi

# Optional sign-in through an external login provider (Authentik, Keycloak,
# Pocket ID, ...). The template fields have names of their own because Unraid
# passes an empty field as an empty variable, and OpenCloud takes an empty
# OC_OIDC_ISSUER as the issuer.
_issuer="${OC_OIDC_ISSUER:-${OIDC_ISSUER:-}}"
_idp_csp=""
if [ -n "${_issuer}" ]; then
    export OC_OIDC_ISSUER="${_issuer}"
    _client="${OC_OIDC_CLIENT_ID:-${OIDC_CLIENT_ID:-}}"
    if [ -n "${_client}" ]; then
        export OC_OIDC_CLIENT_ID="${_client}"
    fi
    case ",${OC_EXCLUDE_RUN_SERVICES:-}," in
        *,idp,*) ;;
        *) export OC_EXCLUDE_RUN_SERVICES="${OC_EXCLUDE_RUN_SERVICES:+${OC_EXCLUDE_RUN_SERVICES},}idp" ;;
    esac
    # The desktop and mobile apps find the provider through OpenCloud's own
    # /.well-known/openid-configuration, and nobody exists in OpenCloud before
    # their first sign-in.
    export PROXY_OIDC_REWRITE_WELLKNOWN="${PROXY_OIDC_REWRITE_WELLKNOWN:-true}"
    export PROXY_AUTOPROVISION_ACCOUNTS="${PROXY_AUTOPROVISION_ACCOUNTS:-true}"
    # OpenCloud finds an account by a claim, by default preferred_username, a
    # name some providers let people choose. Whoever picks admin there would sign
    # in as the admin that init created. The provider assigns the subject, so it
    # cannot be set to admin or a demo user's name, and it often starts with a
    # digit, which the default username rules refuse.
    export PROXY_USER_OIDC_CLAIM="${PROXY_USER_OIDC_CLAIM:-sub}"
    export PROXY_AUTOPROVISION_CLAIM_USERNAME="${PROXY_AUTOPROVISION_CLAIM_USERNAME:-sub}"
    export GRAPH_USERNAME_MATCH="${GRAPH_USERNAME_MATCH:-none}"
    if [ "${PROXY_USER_OIDC_CLAIM}" != "sub" ]; then
        echo "[entrypoint] WARNING: PROXY_USER_OIDC_CLAIM=${PROXY_USER_OIDC_CLAIM} matches sign-ins to OpenCloud accounts by that claim, so whoever can set it to admin or to a demo user's name at the provider signs in as that account"
    fi
    # Without an audience OpenCloud accepts a token the provider issued to any
    # other app as well. Versions before 8.1 ignore the variable.
    if [ "${PROXY_OIDC_ACCESS_TOKEN_VERIFY_METHOD:-jwt}" = "jwt" ]; then
        export PROXY_OIDC_AUDIENCES="${PROXY_OIDC_AUDIENCES:-${_client:-web,OpenCloudDesktop,OpenCloudAndroid,OpenCloudIOS}}"
    fi
    _idp_where="accounts are created at first sign-in"
    if [ -n "${OIDC_ROLE_CLAIM:-}" ]; then
        export PROXY_ROLE_ASSIGNMENT_DRIVER="oidc"
        export PROXY_ROLE_ASSIGNMENT_OIDC_CLAIM="${OIDC_ROLE_CLAIM}"
        _idp_where="${_idp_where}, roles come from the ${OIDC_ROLE_CLAIM} claim"
    fi
    case "${OC_URL}" in
        https://*)
            case "${_issuer}" in
                http://*) echo "[entrypoint] WARNING: the login provider ${_issuer} is http but OpenCloud runs on https; browsers block the sign-in as mixed content, so use the provider's https address" ;;
            esac
            ;;
    esac
    # The web client fetches the provider's endpoints and renews its token in a
    # hidden frame when the provider hands out no refresh token.
    _idp_rest="${_issuer#*://}"
    _idp_origin="${_issuer%%://*}://${_idp_rest%%/*}"
    _idp_csp="directives:
  connect-src:
    - '${_idp_origin}/'
  frame-src:
    - '${_idp_origin}/'"
    echo "[entrypoint] external login provider: ${_issuer} (built-in IdP off, ${_idp_where})"
elif [ -n "${OIDC_ROLE_CLAIM:-}" ]; then
    echo "[entrypoint] OIDC_ROLE_CLAIM is set but the login provider address is empty -> roles stay with OpenCloud"
fi

# Merges CSP files of the form "directives: / <name>: / - <source>" per
# directive, in order of appearance and without duplicates, and prints the
# result in OpenCloud's own quoting. The image has no YAML tool, so this reads
# just that shape: block or flow lists, either quote style, comments, CRLF and
# a BOM. Anything else is skipped with a warning.
merge_csp() {
    awk '
        function warn(what) {
            printf "[entrypoint] WARNING: %s line %d %s, skipped: %s\n", FILENAME, FNR, what, raw > "/dev/stderr"
        }
        function trim(s) {
            sub(/^[ \t]+/, "", s)
            sub(/[ \t]+$/, "", s)
            return s
        }
        function uncomment(s,    i, c, q) {
            q = ""
            for (i = 1; i <= length(s); i++) {
                c = substr(s, i, 1)
                if (q != "") {
                    if (c == q) q = ""
                } else if (c == "\047" || c == "\"") {
                    q = c
                } else if (c == "#" && (i == 1 || substr(s, i - 1, 1) ~ /[ \t]/)) {
                    return substr(s, 1, i - 1)
                }
            }
            return s
        }
        function unquote(v,    q) {
            q = substr(v, 1, 1)
            if (length(v) >= 2 && (q == "\047" || q == "\"") && substr(v, length(v), 1) == q) {
                v = substr(v, 2, length(v) - 2)
                if (q == "\047") gsub("\047\047", "\047", v)
                else gsub(/\\"/, "\"", v)
            }
            return v
        }
        function add(v) {
            v = unquote(trim(v))
            if (v == "") return
            if (!(cur in known)) {
                known[cur] = 1
                order[++directives] = cur
            }
            if (!((cur, v) in seen)) {
                seen[cur, v] = 1
                values[cur, ++count[cur]] = v
            }
        }
        function add_flow(s,    i, c, q, item) {
            q = ""
            item = ""
            for (i = 1; i <= length(s); i++) {
                c = substr(s, i, 1)
                if (q != "") {
                    if (c == q) q = ""
                } else if (c == "\047" || c == "\"") {
                    q = c
                } else if (c == ",") {
                    add(item)
                    item = ""
                    continue
                }
                item = item c
            }
            add(item)
        }
        FNR == 1 {
            indir = 0
            cur = ""
            if (index($0, "\357\273\277") == 1) $0 = substr($0, 4)
        }
        {
            sub(/\r$/, "")
            raw = $0
            line = uncomment($0)
            sub(/[ \t]+$/, "", line)
            if (line ~ /^[ \t]*$/ || line ~ /^---/) next
            if (line !~ /^[ \t]/) {
                indir = (line ~ /^directives:$/)
                cur = ""
                if (!indir) warn("is not under directives:")
                next
            }
            if (!indir) next
            if (line ~ /^[ \t]*-([ \t]|$)/) {
                if (cur == "") warn("has no directive above it")
                else add(substr(trim(line), 2))
                next
            }
            if (match(line, /^[ \t]+[A-Za-z-]+:/)) {
                cur = tolower(trim(substr(line, 1, RLENGTH - 1)))
                rest = trim(substr(line, RLENGTH + 1))
                if (rest ~ /^\[.*\]$/) add_flow(substr(rest, 2, length(rest) - 2))
                else if (rest != "") add(rest)
                next
            }
            warn("is not a CSP directive or source")
        }
        END {
            if (!directives) exit
            print "directives:"
            for (i = 1; i <= directives; i++) {
                d = order[i]
                print "  " d ":"
                for (j = 1; j <= count[d]; j++) {
                    v = values[d, j]
                    gsub("\047", "\047\047", v)
                    print "    - \047" v "\047"
                }
            }
        }
    ' "$@"
}

# OpenCloud merges the file in PROXY_CSP_CONFIG_FILE_LOCATION into its built-in
# Content-Security-Policy, so the wrapper's csp.yaml only carries additions:
# the office editor, the login provider and the user's csp.local.yaml. Lines of
# their own go into csp.local.yaml, since csp.yaml is rewritten at every start.
CSP_FILE="${CONFIG_DIR}/csp.yaml"
CSP_LOCAL="${CONFIG_DIR}/csp.local.yaml"
CSP_MARKER="# managed by the opencloud Unraid wrapper and rewritten at every start; put your own directives into csp.local.yaml"
_csp_local=""
if [ -f "${CSP_LOCAL}" ]; then
    _csp_local="${CSP_LOCAL}"
fi
# shellcheck disable=SC2086
if [ -z "${PROXY_CSP_CONFIG_FILE_LOCATION:-}" ]; then
    _csp="$(printf '%s\n%s\n' "${_oc_csp}" "${_idp_csp}" | merge_csp - ${_csp_local:+"${_csp_local}"})"
    if [ -n "${_csp}" ]; then
        printf '%s\n%s\n' "${CSP_MARKER}" "${_csp}" | ${DROP} sh -c 'cat > "$1"' sh "${CSP_FILE}"
        export PROXY_CSP_CONFIG_FILE_LOCATION="${CSP_FILE}"
        echo "[entrypoint] Content-Security-Policy additions written to ${CSP_FILE}"
    fi
else
    if [ -n "${_oc_csp}${_idp_csp}" ]; then
        echo "[entrypoint] NOTE: PROXY_CSP_CONFIG_FILE_LOCATION is set, so add these directives to ${PROXY_CSP_CONFIG_FILE_LOCATION} yourself, or the office editor or the sign-in is blocked:"
        printf '%s\n%s\n' "${_oc_csp}" "${_idp_csp}" | merge_csp -
    fi
    if [ -n "${_csp_local}" ]; then
        echo "[entrypoint] NOTE: ${CSP_LOCAL} is not read while PROXY_CSP_CONFIG_FILE_LOCATION is set"
    fi
fi

# Optional full-text search. FULLTEXT_SEARCH=true turns on searching inside files,
# not just their names. Apache Tika runs as its own container (apache/tika, port
# 9998); this points OpenCloud's search extractor at it and tells the web UI that
# full-text search is available. TIKA_URL is that container's network-reachable
# URL. Values checked against the OpenCloud search docs. Only files uploaded or
# changed after this get their contents indexed.
_fts="$(printf '%s' "${FULLTEXT_SEARCH:-false}" | tr '[:upper:]' '[:lower:]')"
if [ "${_fts}" = "true" ] && [ -n "${TIKA_URL:-}" ]; then
    export SEARCH_EXTRACTOR_TYPE="tika"
    export SEARCH_EXTRACTOR_TIKA_TIKA_URL="${TIKA_URL}"
    # the extractor fetches file content from the internal CS3 gateway; tolerate
    # its self-signed cert (LAN default, mirrors the web-office data-gateway flag)
    export SEARCH_EXTRACTOR_CS3SOURCE_INSECURE="${SEARCH_EXTRACTOR_CS3SOURCE_INSECURE:-true}"
    export FRONTEND_FULL_TEXT_SEARCH_ENABLED="true"
    echo "[entrypoint] full-text search enabled: Apache Tika at ${TIKA_URL} (content indexing on for new/changed files)"
elif [ "${_fts}" = "true" ]; then
    echo "[entrypoint] FULLTEXT_SEARCH=true but TIKA_URL is empty -> full-text search not enabled"
fi

# ClamAV runs in its own container (opencloudeu/clamav-icap), and OpenCloud's
# antivirus service checks every upload there before it shows up.
if [ -n "${VIRUS_SCAN_URL:-}" ]; then
    case ",${OC_ADD_RUN_SERVICES:-}," in
        *,antivirus,*) ;;
        *) export OC_ADD_RUN_SERVICES="${OC_ADD_RUN_SERVICES:+${OC_ADD_RUN_SERVICES},}antivirus" ;;
    esac
    case ",${POSTPROCESSING_STEPS:-}," in
        *,virusscan,*) ;;
        *) export POSTPROCESSING_STEPS="${POSTPROCESSING_STEPS:+${POSTPROCESSING_STEPS},}virusscan" ;;
    esac
    export ANTIVIRUS_SCANNER_TYPE="${ANTIVIRUS_SCANNER_TYPE:-icap}"
    export ANTIVIRUS_ICAP_URL="${VIRUS_SCAN_URL}"
    echo "[entrypoint] virus scanning enabled: every upload is checked at ${VIRUS_SCAN_URL}"
fi

# BRANDING_APP=true adds an admin-only "Branding" app to the web UI: the extension
# in the apps folder, the proxy route /brandingsvc/ and brandingd on loopback.
# Switching it off removes the editor and keeps the saved branding in effect.
BRANDING_SHARE="/usr/local/share/opencloud-branding"
BRANDING_APPS_DIR="${DATA_DIR}/web/assets/apps/branding"
BRANDING_ASSETS="${DATA_DIR}/web/assets/themes/_branding"
BRANDING_STATE="${DATA_DIR}/branding/state.json"
_branding="$(printf '%s' "${BRANDING_APP:-false}" | tr '[:upper:]' '[:lower:]')"

# OpenCloud drops the whole file when a top-level key appears twice, and it
# only routes through the policy named default. The route counts when
# endpoint, backend and unprotected sit in the same list item of that policy.
if [ "${_branding}" = "true" ] && [ "${_own_proxy}" = "true" ]; then
    if [ -f "${PROXY_FILE}" ] && [ "$(awk '/^additional_policies:/ { n++ } END { print n + 0 }' "${PROXY_FILE}")" -gt 1 ]; then
        echo "[entrypoint] WARNING: your own ${PROXY_FILE} has more than one additional_policies key, so OpenCloud ignores the whole file and the branding app stays off; merge them into one"
        _branding="false"
    elif [ -f "${PROXY_FILE}" ] && awk '
        function item_end() { if (ep && be && un && policy == "default") found = 1; ep = 0; be = 0; un = 0 }
        /^[[:space:]]*-[[:space:]]/ { item_end() }
        /^[[:space:]]*(-[[:space:]]+)?name:/ {
            policy = $0
            sub(/^[[:space:]]*(-[[:space:]]+)?name:[[:space:]]*/, "", policy)
            sub(/[[:space:]]*(#.*)?$/, "", policy)
            gsub(/["\047]/, "", policy)
        }
        /^[[:space:]]*(-[[:space:]]+)?endpoint:[[:space:]]*["\047]?\/brandingsvc\/["\047]?[[:space:]]*(#.*)?$/ { ep = 1 }
        /^[[:space:]]*(-[[:space:]]+)?backend:[[:space:]]*["\047]?http:\/\/127\.0\.0\.1:9299\/?["\047]?[[:space:]]*(#.*)?$/ { be = 1 }
        /^[[:space:]]*(-[[:space:]]+)?unprotected:[[:space:]]*(true|True|TRUE)[[:space:]]*(#.*)?$/ { un = 1 }
        END { item_end(); exit !found }
    ' "${PROXY_FILE}"; then
        echo "[entrypoint] branding app uses the /brandingsvc/ route from your ${PROXY_FILE}"
    else
        echo "[entrypoint] WARNING: BRANDING_APP=true but your own ${PROXY_FILE} has no /brandingsvc/ route in the default policy with unprotected: true, so the branding app stays off; add the route from the README"
        _branding="false"
    fi
fi

# The target user does the writing, so a symlink planted in a volume cannot
# make root write outside it. If the install fails, the app stays off and
# OpenCloud still starts.
# shellcheck disable=SC2086
if [ "${_branding}" = "true" ]; then
    # Removing the directory itself drops a symlink instead of following it.
    if ! { ${DROP} rm -rf "${BRANDING_APPS_DIR}" \
        && ${DROP} mkdir -p "${BRANDING_APPS_DIR}" "${BRANDING_ASSETS}" "${DATA_DIR}/branding" \
        && ${DROP} cp -R "${BRANDING_SHARE}/app/." "${BRANDING_APPS_DIR}/"; }; then
        echo "[entrypoint] WARNING: could not install the branding app into ${BRANDING_APPS_DIR} as ${PUID}:${PGID}, so it stays off; if ${DATA_DIR}/web belongs to root, chown -R ${PUID}:${PGID} ${DATA_DIR}/web in the container fixes it"
        _branding="false"
    # mkdir -p passes on folders that root created by hand, and brandingd could
    # not save into those.
    elif ! ${DROP} test -w "${BRANDING_ASSETS}" || ! ${DROP} test -w "${DATA_DIR}/branding"; then
        echo "[entrypoint] WARNING: ${BRANDING_ASSETS} or ${DATA_DIR}/branding is not writable for ${PUID}:${PGID}, so the branding app stays off; chown -R ${PUID}:${PGID} ${DATA_DIR}/web ${DATA_DIR}/branding in the container fixes it"
        _branding="false"
    else
        _proxy_routes="${_proxy_routes}
      - endpoint: /brandingsvc/
        backend: http://127.0.0.1:9299
        unprotected: true"
    fi
fi
# shellcheck disable=SC2086
if [ "${_branding}" != "true" ]; then
    ${DROP} rm -rf "${BRANDING_APPS_DIR}" || echo "[entrypoint] WARNING: could not remove ${BRANDING_APPS_DIR}"
fi

# OpenCloud drops the whole file when a top-level key appears twice, so all
# managed routes go into one policy list.
# shellcheck disable=SC2086
if [ "${_own_proxy}" = "false" ]; then
    if [ -n "${_proxy_routes}" ]; then
        ${DROP} sh -c 'cat > "$1"' sh "${PROXY_FILE}" <<EOF
${PROXY_MARKER}
additional_policies:
  - name: default
    routes:${_proxy_routes}
EOF
    elif [ -f "${PROXY_FILE}" ]; then
        ${DROP} rm -f "${PROXY_FILE}"
        echo "[entrypoint] removed the managed ${PROXY_FILE}, no route needs it any more"
    fi
fi

# The saved themes list is a copy of the base theme, which a new image can
# change. brandingd also moves a corrupt state.json aside and drops image names
# it does not trust or cannot find, so the background below is read after it ran.
if [ -f "${BRANDING_STATE}" ]; then
    # shellcheck disable=SC2086
    if BRANDING_DATA_DIR="${DATA_DIR}" ${DROP} /usr/local/bin/brandingd -regenerate; then
        echo "[entrypoint] saved branding regenerated for this image's base theme"
    else
        echo "[entrypoint] WARNING: brandingd -regenerate exited with $?, saved branding left as it was"
    fi
fi

# Any IDP_LOGIN_BACKGROUND_URL hides OpenCloud's login artwork, so it needs a saved image.
_bg_file=""
if [ -f "${BRANDING_STATE}" ]; then
    _bg_file="$(sed -n 's/^  "background": "\([^"]*\)".*/\1/p' "${BRANDING_STATE}")"
    case "${_bg_file}" in
        *[!a-z0-9.-]*) _bg_file="" ;;
    esac
    if [ -n "${_bg_file}" ] && [ ! -f "${BRANDING_ASSETS}/${_bg_file}" ]; then
        echo "[entrypoint] WARNING: the saved login background ${_bg_file} is missing, so the login page keeps OpenCloud's own"
        _bg_file=""
    fi
fi

if [ "${_branding}" = "true" ]; then
    # A file under IDP_ASSET_PATH replaces the IDP's embedded one. The image's
    # sign-in page loads login.js, which applies the saved branding on every
    # load, so IDP_LOGIN_BACKGROUND_URL stays unset.
    if [ -z "${IDP_ASSET_PATH:-}" ]; then
        export IDP_ASSET_PATH="${BRANDING_SHARE}/idp"
    else
        echo "[entrypoint] IDP_ASSET_PATH is set, so the login page keeps OpenCloud's title, footer and favicon, and adding or removing the login background needs a restart"
        if [ -n "${_bg_file}" ]; then
            export IDP_LOGIN_BACKGROUND_URL="/brandingsvc/login-background"
        fi
    fi
    # OpenCloud reads PROXY_TLS with strconv.ParseBool, so these all mean false.
    case "${PROXY_TLS}" in
        0 | f | F | false | FALSE | False) _scheme="http" ;;
        *) _scheme="https" ;;
    esac
    # brandingd reaches OpenCloud through the proxy, on whatever port it listens.
    _proxy_addr="${PROXY_HTTP_ADDR:-0.0.0.0:9200}"
    # shellcheck disable=SC2086
    BRANDING_OPENCLOUD_URL="${_scheme}://127.0.0.1:${_proxy_addr##*:}" \
    BRANDING_DATA_DIR="${DATA_DIR}" \
        ${DROP} sh -c 'while :; do
            /usr/local/bin/brandingd || echo "[entrypoint] brandingd exited with $?, restarting in 5s"
            sleep 5
        done' &
    echo "[entrypoint] branding admin app enabled (app menu -> Branding, admins only)"
elif [ -n "${_bg_file}" ]; then
    export IDP_LOGIN_BACKGROUND_URL="/themes/_branding/${_bg_file}"
fi

# A bleve index that cannot be opened fails the search service five times, and
# the supervisor then stops the whole server (issue #31). searchindex moves such
# an index to <name>.broken, so the service starts on a fresh, empty one.
SEARCH_DIR="${SEARCH_ENGINE_BLEVE_DATA_PATH:-${OC_BASE_DATA_PATH:-${DATA_DIR}}/search}"
SEARCH_PENDING="${SEARCH_DIR}/.reindex-pending"
# shellcheck disable=SC2086
if ! _moved="$(${DROP} /usr/local/bin/searchindex "${SEARCH_DIR}")"; then
    echo "[entrypoint] WARNING: could not check the search index in ${SEARCH_DIR}"
fi
if [ -n "${_moved}" ]; then
    printf '%s\n' "${_moved}" | sed 's/^/[entrypoint] search index /'
fi

_index_dirs() {
    for _d in "${SEARCH_DIR}"/bleve "${SEARCH_DIR}"/bleve-v*; do
        case "${_d}" in
            *.broken) ;;
            *) if [ -d "${_d}" ]; then printf '%s ' "${_d##*/}"; fi ;;
        esac
    done
}
_indexes_before="$(_index_dirs)"

_new_index() {
    for _d in $(_index_dirs); do
        case " ${_indexes_before} " in
            *" ${_d} "*) ;;
            *) return 0 ;;
        esac
    done
    return 1
}

# The search service creates a missing index empty. When it does so on data that
# already had an index, because one was moved aside above or a new image changed
# the index schema, every space is indexed again once the service answers. The
# pending marker carries an unfinished run over to the next start.
if [ -f "${SEARCH_PENDING}" ] || [ -n "${_indexes_before}${_moved}" ]; then
    # shellcheck disable=SC2086
    (
        if [ ! -f "${SEARCH_PENDING}" ]; then
            _i=0
            until _new_index; do
                _i=$((_i + 1))
                if [ "${_i}" -gt 120 ]; then exit 0; fi
                sleep 5
            done
            ${DROP} touch "${SEARCH_PENDING}"
        fi
        echo "[entrypoint] filling the new search index, indexing all spaces in the background"
        _i=0
        while :; do
            _start="$(date +%s)"
            if ${DROP} opencloud search index --all-spaces --force-rescan --insecure </dev/null; then
                ${DROP} rm -f "${SEARCH_PENDING}"
                echo "[entrypoint] search index rebuilt"
                break
            fi
            # A quick failure means the search service does not answer yet.
            _i=$((_i + 1))
            if [ $(($(date +%s) - _start)) -gt 60 ] || [ "${_i}" -ge 20 ]; then
                echo "[entrypoint] WARNING: indexing the spaces failed, it is tried again on the next start; to run it by hand: opencloud search index --all-spaces --force-rescan --insecure"
                break
            fi
            sleep 15
        done
    ) &
fi

# The posix driver finds a personal space only through the attributes on its
# folder. When they are lost, for example because a folder was copied over it,
# the space vanishes from the web UI without an error and OpenCloud does not
# rebuild it (issue #31).
if [ "${STORAGE_USERS_DRIVER:-posix}" = "posix" ]; then
    for _space in "${STORAGE_USERS_POSIX_ROOT:-${OC_BASE_DATA_PATH:-${DATA_DIR}}/storage/users}"/users/*/; do
        if [ -d "${_space}" ] && ! getfattr -n user.oc.space.id "${_space}" >/dev/null 2>&1; then
            echo "[entrypoint] WARNING: ${_space%/} has lost its OpenCloud attributes, so that account's Personal space is missing; see \"Personal is gone\" under Troubleshooting in the guide"
        fi
    done
    # Files set on an install that already had files: OpenCloud starts on the
    # new folder and the old files stay in Data without showing up anywhere.
    _default_root="${OC_BASE_DATA_PATH:-${DATA_DIR}}/storage/users"
    if [ "${STORAGE_USERS_POSIX_ROOT:-${_default_root}}" != "${_default_root}" ] \
        && [ -n "$(find "${_default_root}/users" -mindepth 2 -maxdepth 2 ! -name '.oc-*' 2>/dev/null | head -n 1)" ]; then
        echo "[entrypoint] WARNING: ${_default_root}/users still holds files from before the Files path was set, and OpenCloud no longer shows them; see \"Files in a separate folder\" in the guide to move them over"
    fi
fi

# OpenCloud 9 reads a service account for guest links from opencloud.yaml, and
# without it the server stops as soon as guest links are switched on. A config
# from before 9 lacks it, so its first start on 9 applies OpenCloud's own config
# migration (init --diff) once and keeps the old file as a backup. The patch
# also drops the thumbnails block that 9 ignores. One that would remove any
# other line, such as a setting added by hand, is left for the admin to review.
# init --diff prints the secrets, so its output stays out of the log.
CONFIG_FILE="${CONFIG_DIR}/opencloud.yaml"
CONFIG_PATCH="${CONFIG_DIR}/opencloud.config.patch"
_oc_major="$(opencloud version --skip-services 2>/dev/null | awk '/^Version:/ { split($2, v, "."); print v[1] + 0; exit }')"
# shellcheck disable=SC2086
if [ -f "${CONFIG_FILE}" ] && [ "${_oc_major:-0}" -ge 9 ] && ! grep -q '^auth_guest:' "${CONFIG_FILE}"; then
    ${DROP} rm -f "${CONFIG_PATCH}"
    _backup="${CONFIG_FILE}.$(date +%Y-%m-%d-%H-%M-%S).backup"
    if ! ${DROP} env -u IDM_ADMIN_PASSWORD -u ADMIN_PASSWORD \
        opencloud init --diff --config-path "${CONFIG_DIR}" --insecure "${OC_INSECURE}" </dev/null >/dev/null 2>&1; then
        echo "[entrypoint] WARNING: opencloud init --diff failed, so ${CONFIG_FILE} stays as it is and guest links cannot be switched on, see \"Moving from OpenCloud 7.2 to 9\" in the guide"
    elif [ ! -f "${CONFIG_PATCH}" ]; then
        :
    elif ! awk '
        /^(---|\+\+\+) / { next }
        /^@@/ { top = ""; next }
        /^[- ][^ ]/ { top = substr($0, 2); sub(/:.*/, "", top) }
        /^-/ && top != "thumbnails" { bad = 1 }
        END { exit bad }
    ' "${CONFIG_PATCH}"; then
        echo "[entrypoint] WARNING: the OpenCloud 9 config migration in ${CONFIG_PATCH} would remove more than the old thumbnails settings, so ${CONFIG_FILE} stays as it is. Review and apply it by hand, see \"Moving from OpenCloud 7.2 to 9\" in the guide"
    elif ${DROP} cp -p "${CONFIG_FILE}" "${_backup}" \
        && ${DROP} patch --dry-run -s "${CONFIG_FILE}" "${CONFIG_PATCH}" >/dev/null \
        && ${DROP} patch -s "${CONFIG_FILE}" "${CONFIG_PATCH}" >/dev/null; then
        ${DROP} rm -f "${CONFIG_PATCH}"
        echo "[entrypoint] migrated ${CONFIG_FILE} for OpenCloud 9 (guest link service account added), the previous file is ${_backup}"
    else
        ${DROP} cp -p "${_backup}" "${CONFIG_FILE}" || true
        echo "[entrypoint] WARNING: could not apply ${CONFIG_PATCH}, so ${CONFIG_FILE} stays as it is, see \"Moving from OpenCloud 7.2 to 9\" in the guide"
    fi
fi

# First-boot init writes ${CONFIG_DIR}/opencloud.yaml and consumes
# IDM_ADMIN_PASSWORD. On later boots the file exists and init exits non-zero,
# which is ignored.
#
# 'opencloud init' reads --insecure, a string flag whose default "ask" opens an
# interactive prompt. Without a TTY that prompt loops on EOF forever and the
# container hangs on a fresh install, so an explicit value is always passed and
# stdin comes from /dev/null. Leave out --force-overwrite: it regenerates every
# service secret and the admin password on each boot.
echo "[entrypoint] running 'opencloud init' (harmless error if already initialised)"
# shellcheck disable=SC2086
${DROP} opencloud init --insecure "${OC_INSECURE}" </dev/null || true

# House ready banner, the last block this wrapper prints before the OpenCloud
# server takes over the log. Nothing can run after the exec below, so the status
# line marks the handoff rather than a verified health check.
/usr/local/bin/print-banner.sh "OpenCloud" "Cloud storage & collaboration platform, plug-and-play for Unraid"
printf '  \033[0;32m✓ OPENCLOUD IS READY\033[0m - Handing off to the OpenCloud server now\n'
echo ""

# Hand off: replace the shell with the server, dropped to the target user.
# shellcheck disable=SC2086
exec ${DROP} opencloud server
