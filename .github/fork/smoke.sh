#!/usr/bin/env bash
# Generate Connect code from an edition 2026 file with the patched generator and
# compile it against the library in the same tree.
# Usage: smoke.sh <patched-tree>. Set BUF to a buf binary to skip building one.
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
tree=$(cd "${1:?expected the patched tree}" && pwd)
buf_version=$(tr -d '[:space:]' < "$here/buf-version")
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/bin" "$work/proj/proto"

# protoc-gen-go comes from the protobuf version in the tree's go.mod, so it is the one
# the code is compiled against.
(cd "$tree" && go build -o "$work/bin/protoc-gen-connect-go" ./cmd/protoc-gen-connect-go \
  && go build -o "$work/bin/protoc-gen-go" google.golang.org/protobuf/cmd/protoc-gen-go)
if [[ -z ${BUF:-} ]]; then
  GOBIN="$work/bin" go install "github.com/bufbuild/buf/cmd/buf@$buf_version"
  BUF=$work/bin/buf
fi

cp "$here/smoke/m.proto" "$work/proj/proto/m.proto"
cd "$work/proj"
cat > buf.yaml <<YAML
version: v2
modules:
  - path: proto
YAML
cat > buf.gen.yaml <<YAML
version: v2
plugins:
  - local: $work/bin/protoc-gen-go
    out: gen
    opt: paths=source_relative
  - local: $work/bin/protoc-gen-connect-go
    out: gen
    opt: paths=source_relative
YAML
"$BUF" generate
# The generator names its output after go_package, so look for it by suffix.
test -s gen/m.pb.go
connect_files=$(find gen -name '*.connect.go')
test -n "$connect_files"
echo "generated: $connect_files"

cat > go.mod <<GOMOD
module example.test/smoke

go 1.26.0

require connectrpc.com/connect/v2 v2.0.0

replace connectrpc.com/connect/v2 => $tree
GOMOD
GOFLAGS=-mod=mod go build ./...
echo "smoke: edition 2026 code generated and compiled."
