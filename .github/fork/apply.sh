#!/usr/bin/env bash
# Apply the fork's change to an upstream release tree: accept protobuf edition 2026.
# Usage: apply.sh <upstream-tree>. Commands, not a stored patch, so a new upstream
# release cannot conflict.
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
tree=${1:?expected the upstream tree to change}
protobuf=$(tr -d '[:space:]' < "$here/protobuf-version")
[[ $protobuf =~ ^v[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?$ ]]
cd "$tree"

main=cmd/protoc-gen-connect-go/main.go
test_file=cmd/protoc-gen-connect-go/main_test.go
from_main='plugin.SupportedEditionsMaximum = descriptorpb.Edition_EDITION_2024'
to_main='plugin.SupportedEditionsMaximum = descriptorpb.Edition_EDITION_2026'
from_test='int32(descriptorpb.Edition_EDITION_2024)'
to_test='int32(descriptorpb.Edition_EDITION_2026)'

# Count the lines of a file that contain a fixed string.
count() { grep -cF -- "$1" "$2" || true; }

# replace FILE FROM TO LINES: change FROM to TO on exactly LINES lines, or fail.
replace() {
  local file=$1 from=$2 to=$3 want=$4 found
  found=$(count "$from" "$file")
  if [[ $found != "$want" ]]; then
    echo "$file: expected $want line(s) with '$from', found $found. Review the release manually." >&2
    exit 1
  fi
  FROM=$from TO=$to perl -pi -e 'BEGIN { $f = $ENV{FROM}; $t = $ENV{TO} } s/\Q$f\E/$t/' "$file"
  if [[ $(count "$from" "$file") != 0 || $(count "$to" "$file") != "$want" ]]; then
    echo "$file: the replacement did not change exactly $want line(s)." >&2
    exit 1
  fi
  echo "$file: changed $want line(s)."
}

# Step 1. Upstream may already accept edition 2026: then the fork is not needed.
if [[ $(count "$from_main" "$main") == 0 ]]; then
  max=$(sed -n 's/.*plugin\.SupportedEditionsMaximum = descriptorpb\.Edition_EDITION_\([0-9]\{4\}\).*/\1/p' "$main")
  if [[ $max =~ ^[0-9]{4}$ ]] && ((max >= 2026)); then
    echo "This upstream release already declares edition $max as the maximum. The fork is no longer needed: retire it, do not publish." >&2
  else
    echo "$main: no SupportedEditionsMaximum line to change (found '${max:-none}'). Review the release manually." >&2
  fi
  exit 1
fi
replace "$main" "$from_main" "$to_main" 1

# Step 2. The protobuf runtime that knows edition 2026.
go get "google.golang.org/protobuf@$protobuf"
go mod tidy

# Step 3. TestGenerate asserts the maximum edition in two places.
replace "$test_file" "$from_test" "$to_test" 2
