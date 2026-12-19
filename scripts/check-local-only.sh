#!/bin/sh
# Catch common network regressions without opening a connection.
set -eu
cd "$(dirname "$0")/.."
app=build/GazeMirror.app
binary="$app/Contents/MacOS/GazeMirror"
if [ ! -x "$binary" ]; then
    echo "Run ./build.sh first." >&2
    exit 1
fi

# Check source too, including APIs optimized out of the executable.
apis='URLSession|URLRequest|NSURLConnection|URLProtocol|URLDownload|CFNetwork|CFHTTP|CFSocket|CFStreamCreatePairWithSocket|NWConnection|NWListener|NWBrowser|NWPathMonitor|NetService|WKWebView|WebSocket|NSUbiquitousKeyValueStore|CKContainer|MCNearbyService|MultipeerConnectivity|AsyncImage'
modules='import[[:space:]]+(Network|FoundationNetworking|WebKit|CloudKit|NetworkExtension|SafariServices)([^[:alnum:]_]|$)'
sockets='(^|[^[:alnum:]_])(socket|connect|connectx|getaddrinfo|gethostbyname|sendto|sendmsg|listen|bind|nw_connection_create)[[:space:]]*[(]'
if grep -nEi "$apis|$modules|$sockets|(https?|wss?|ftp)://" Sources/GazeMirror/*.swift; then
    echo "GazeMirror must work locally. Review the network references above." >&2
    exit 1
else
    [ "$?" -eq 1 ] || exit 1
fi

# Check the signed product for linked APIs and capabilities as well.
imports=$(nm -u "$binary")
libraries=$(otool -L "$binary")
entitlements=$(codesign -d --entitlements - "$app")
if printf '%s\n' "$imports" "$libraries" "$entitlements" |
    grep -E "$apis|_(socket|connect|connectx|getaddrinfo|gethostbyname|sendto|sendmsg|listen|bind)$|_nw_(connection|listener|browser)_|/(Network|CFNetwork|CloudKit|WebKit|MultipeerConnectivity)\.framework/|com\.apple\.security\.network\.|com\.apple\.developer\.icloud"; then
    echo "Unexpected networking capability in GazeMirror." >&2
    exit 1
else
    [ "$?" -eq 1 ] || exit 1
fi
echo "Local-only checks passed for app source, imports, frameworks and entitlements."
