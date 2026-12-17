#!/usr/bin/env bash
# Build the generator the way upstream's goreleaser config does: same archive
# names, same layout (binary and LICENSE at the top), same checksums file.
# Usage: build.sh <tree> <fork-tag> <output-dir>
set -euo pipefail

tree=$(cd "${1:?expected the tree to build}" && pwd)
tag=${2:?expected the fork tag}
out=${3:?expected an output directory}
[[ $tag =~ ^v[0-9]+\.[0-9]+\.[0-9]+-[a-z]+\.[1-9][0-9]*$ ]]
mkdir -p "$out"
out=$(cd "$out" && pwd)
name=protoc-gen-connect-go

sha256() {
  if command -v sha256sum > /dev/null; then sha256sum "$@"; else shasum -a 256 "$@"; fi
}

stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
assets=()
for target in linux/amd64 linux/arm64 darwin/amd64 darwin/arm64 windows/amd64 windows/arm64; do
  goos=${target%/*}
  goarch=${target#*/}
  case $goos in linux) os=Linux ;; darwin) os=Darwin ;; windows) os=Windows ;; esac
  case $goarch in amd64) arch=x86_64 ;; arm64) if [[ $goos == linux ]]; then arch=aarch64; else arch=arm64; fi ;; esac
  bin=$name
  if [[ $goos == windows ]]; then bin=$name.exe; fi
  dir=$stage/$goos-$goarch
  mkdir -p "$dir"
  (cd "$tree" && CGO_ENABLED=0 GOOS=$goos GOARCH=$goarch go build -ldflags '-s -w' -o "$dir/$bin" ./cmd/protoc-gen-connect-go)
  cp "$tree/LICENSE" "$dir/LICENSE"
  if [[ $goos == windows ]]; then
    asset=$name-$tag-$os-$arch.zip
    (cd "$dir" && zip -q -X "$out/$asset" "$bin" LICENSE)
  else
    asset=$name-$tag-$os-$arch.tar.gz
    tar -czf "$out/$asset" -C "$dir" "$bin" LICENSE
  fi
  assets+=("$asset")
done
(cd "$out" && sha256 "${assets[@]}" > "$name-$tag-checksums.txt")
ls -l "$out"
