#!/bin/sh
# Installs what builds hemo apps for Linux servers, into ~/.hemo. It works on a Mac, without Docker.
#
# This is the official Zig release, used as a C compiler and linker. It doesn't use sudo or touch
# another Zig or Clang on your system. To uninstall, delete ~/.hemo/tools/zig.
set -eu

ZIG_VERSION=0.17.1
# Ubuntu 24.04's C library. Binaries also run on systems with a newer one.
GLIBC=2.39

case "$(uname -sm)" in
    "Darwin arm64")  host=aarch64-macos sum=75f1bc7a1e9852f17ec9a0c1895f767c4ec56d46bc8a834920eece1d0359dd8d ;;
    "Darwin x86_64") host=x86_64-macos  sum=9af07b20319fbd0c92ee46ad23e81d6a782b1aaea2cfb8dcbff35f1d2c7ddbb7 ;;
    "Linux aarch64") host=aarch64-linux sum=a1546d5646eb184437918d6635ca6b762a0e889eac09cef720ee7a1ed3fe7795 ;;
    "Linux x86_64")  host=x86_64-linux  sum=3581863e3cbcfd0fce0efc682ce7e9e93da96668a977791d356a26d2a7e9b17a ;;
    *) echo "install-linux-builder: no build for $(uname -sm)" >&2; exit 1 ;;
esac

tools="$HOME/.hemo/tools"
# Changes to the wrappers below need a new number, so that they replace an existing install.
wanted="$ZIG_VERSION wrappers-2"
if [ "$(cat "$tools/zig/installed" 2>/dev/null)" = "$wanted" ]; then
    echo "The Linux builder is already installed: $tools/zig"
    exit 0
fi

mkdir -p "$tools"
work=$(mktemp -d "$tools/.zig-XXXXXX")
trap 'rm -rf "$work"' EXIT
archive="$work/zig.tar.xz"
curl --proto '=https' --tlsv1.2 -fsSL -o "$archive" "https://ziglang.org/download/$ZIG_VERSION/zig-$host-$ZIG_VERSION.tar.xz"
if command -v sha256sum >/dev/null 2>&1; then actual=$(sha256sum "$archive"); else actual=$(shasum -a 256 "$archive"); fi
if [ "${actual%% *}" != "$sum" ]; then
    echo "install-linux-builder: the Zig download does not match its expected checksum; nothing was installed" >&2
    exit 1
fi
tar -xJf "$archive" -C "$work"

# Blood lets C packages read headers only from the project and from the compiler's own `include`
# folder, so Zig's headers go there.
new="$work/new"
mkdir -p "$new/bin" "$new/include"
mv "$work/zig-$host-$ZIG_VERSION/zig" "$new/zig"
mv "$work/zig-$host-$ZIG_VERSION/lib" "$new/include/zig"
mv "$work/zig-$host-$ZIG_VERSION/LICENSE" "$new/LICENSE"

# Zig names processors differently from Clang and lacks a few linker options. The dropped ones:
# - push-state, pop-state, icf, (no)pack-relative-relocs: size and tidiness only.
# - no-dependent-libraries: stops an object file from asking for extra libraries. None of the C
#   libraries that hemo and Blood ship ask for any.
for arch in aarch64 x86_64; do
    cat > "$new/bin/$arch-unknown-linux-gnu-clang" <<WRAPPER
#!/bin/sh
root=\$(cd "\$(dirname "\$0")/.." && pwd)
export ZIG_LIB_DIR="\$root/include/zig"
case "\$*" in --version|-v|"-v -###") exec "\$root/zig" cc -target $arch-linux-gnu "\$@" ;; esac
n=\$#
link=-pie
for x in "\$@"; do
    case "\$x" in -c|-E|-S|-r|-shared) link= ;; esac
    case "\$x" in
        --target=*|-fuse-ld=*|--ld-path=*|--) ;;
        -Wl,--no-dependent-libraries|-Wl,--push-state|-Wl,--pop-state|-Wl,--icf=safe|-Wl,-z,nopack-relative-relocs|-Wl,-z,pack-relative-relocs) ;;
        -march=armv8.2-a+dotprod+lse) set -- "\$@" -mcpu=generic+v8_2a+dotprod+lse ;;
        -march=x86-64-v3) set -- "\$@" -mcpu=x86_64_v3 ;;
        *) set -- "\$@" "\$x" ;;
    esac
done
shift "\$n"
exec "\$root/zig" cc -target $arch-linux-gnu.$GLIBC \$link "\$@"
WRAPPER
    chmod +x "$new/bin/$arch-unknown-linux-gnu-clang"
done
echo "$wanted" > "$new/installed"
rm -rf "$tools/zig"
mv "$new" "$tools/zig"
echo "Installed: $tools/zig"
