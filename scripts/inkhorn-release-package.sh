#!/usr/bin/env bash
# INKHORN: points Package.swift at a release's XCFramework (INKHORN.md, "Releases").
# Usage: scripts/inkhorn-release-package.sh 0.7.2-inkhorn.N <sha256 from the draft release>
set -euo pipefail

version="${1:?version, for example 0.7.2-inkhorn.4}"
checksum="${2:?SHA-256 from the draft release}"
[[ "$version" =~ ^0\.7\.2-inkhorn\.[0-9]+$ ]] || { echo "version must look like 0.7.2-inkhorn.N" >&2; exit 1; }
[[ "$checksum" =~ ^[0-9a-f]{64}$ ]] || { echo "checksum must be 64 lowercase hex characters" >&2; exit 1; }

package="$(cd -- "$(dirname "$0")/.." && pwd -P)/Package.swift"
sed -i '' -E \
    -e "s#(releases/download/)0\.7\.2-inkhorn\.[0-9]+(/automergeFFI\.xcframework\.zip)#\1${version}\2#" \
    -e "s#(checksum: \")[0-9a-f]{64}(\")#\1${checksum}\2#" \
    "$package"
grep -n "releases/download\|checksum:" "$package"
