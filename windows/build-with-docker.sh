#!/bin/sh
set -eu
cd "$(dirname "$0")"
mkdir -p build
DRIVER=
if [ -f driver/build/package/TandemPad.dll ]; then
    DRIVER="/resource:driver/build/package/TandemPad.dll,TandemDesk.Setup.TandemPad.dll /resource:driver/build/package/TandemPad.inf,TandemDesk.Setup.TandemPad.inf /resource:driver/build/package/TandemPad.cat,TandemDesk.Setup.TandemPad.cat /resource:driver/build/package/TandemPad.cer,TandemDesk.Setup.TandemPad.cer"
    echo "Embedding the gamepad driver package"
fi
docker run --rm -v "$PWD:/work" -w /work mono:latest sh -c "csc -noconfig @mono-build.rsp -optimize+ -target:winexe -platform:anycpu $DRIVER -out:build/TandemDesk.exe \$(find src -name '*.cs')"
echo "Built $PWD/build/TandemDesk.exe"
