#!/bin/sh
set -eu
cd "$(dirname "$0")"
mkdir -p build
docker run --rm -v "$PWD:/work" -w /work mono:latest sh -c 'csc -noconfig @mono-build.rsp -optimize+ -target:winexe -platform:anycpu -out:build/TandemDesk.exe $(find src -name "*.cs")'
echo "Built $PWD/build/TandemDesk.exe"
