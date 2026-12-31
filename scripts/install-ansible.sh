#!/bin/sh
# Installs the Ansible version hemo's server configuration will use, into ~/.hemo.
#
# You don't need Python: this fetches a private copy, because Ansible needs a newer one than
# Ubuntu 24.04 ships. It doesn't use sudo and doesn't change your system's Python or Ansible.
# To uninstall, delete ~/.hemo/tools.
set -eu

UV_VERSION=0.14.0
PYTHON_VERSION=3.13
ANSIBLE_VERSION=2.22.1

case "$(uname -sm)" in
    "Darwin arm64")  target=aarch64-apple-darwin      sum=9f29a3f22aff771cb5695eb5e3f77e359177e6d09ea0278b0aa3928ec6b63fb1 ;;
    "Darwin x86_64") target=x86_64-apple-darwin       sum=07fdb9ee2c47f75a690aa112499a47795d16f4d4c6003e1fb039d129a7f75f45 ;;
    "Linux aarch64") target=aarch64-unknown-linux-gnu sum=8c02faed8eca1fba99194a9ee56c4795ff78d894bb28559cc2898257d7a88fef ;;
    "Linux x86_64")  target=x86_64-unknown-linux-gnu  sum=5ef099434875a9c9178db4c6d058b829f9b0619aaf9258ee38dec848acc216b9 ;;
    *) echo "install-ansible: no build for $(uname -sm)" >&2; exit 1 ;;
esac

tools="$HOME/.hemo/tools"
ansible="$tools/bin/ansible-playbook"

if [ -x "$ansible" ] && "$ansible" --version 2>/dev/null | head -n 1 | grep -qF "core $ANSIBLE_VERSION]"; then
    echo "Ansible $ANSIBLE_VERSION is already installed: $ansible"
    exit 0
fi

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
archive="$work/uv.tar.gz"
curl --proto '=https' --tlsv1.2 -fsSL -o "$archive" \
    "https://github.com/astral-sh/uv/releases/download/$UV_VERSION/uv-$target.tar.gz"
if command -v sha256sum >/dev/null 2>&1; then actual=$(sha256sum "$archive"); else actual=$(shasum -a 256 "$archive"); fi
if [ "${actual%% *}" != "$sum" ]; then
    echo "install-ansible: the uv download does not match its expected checksum; nothing was installed" >&2
    exit 1
fi
tar -xzf "$archive" -C "$work"

# Everything uv writes stays under ~/.hemo/tools.
export UV_PYTHON_INSTALL_DIR="$tools/python" UV_TOOL_DIR="$tools/packages" UV_TOOL_BIN_DIR="$tools/bin" UV_CACHE_DIR="$work/cache"
"$work/uv-$target/uv" --no-config tool install --quiet --force --managed-python --python "$PYTHON_VERSION" "ansible-core==$ANSIBLE_VERSION"
"$ansible" --version 2>/dev/null | head -n 1
echo "Installed: $ansible"
