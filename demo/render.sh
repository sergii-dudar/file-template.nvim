#!/usr/bin/env bash
# Render demo/demo.gif with VHS (https://github.com/charmbracelet/vhs; `brew install vhs`).
#
# The tape runs the Neovim of this machine with its real config, so it needs this plugin, LuaSnip and
# Neo-tree. The demo project is a throwaway folder, built again at each run. Its path shows in the tree
# of the demo, so keep it short: set DEMO_PROJECT to change it (the folder name must be `acme-shop`).
set -euo pipefail

demo_dir="$(cd "$(dirname "$0")" && pwd)"
export DEMO_PROJECT="${DEMO_PROJECT:-/tmp/acme-shop}"

if ! command -v vhs >/dev/null; then
    echo "vhs is not on PATH" >&2
    exit 1
fi
if [[ "$(basename "$DEMO_PROJECT")" != "acme-shop" ]]; then
    echo "DEMO_PROJECT must end with /acme-shop: the script deletes this folder" >&2
    exit 1
fi

package_dir="$DEMO_PROJECT/src/main/java/com/acme/order"
rm -rf "$DEMO_PROJECT"
mkdir -p "$package_dir" "$DEMO_PROJECT/src/test/java/com/acme/order"

cat >"$package_dir/Order.java" <<'JAVA'
package com.acme.order;

import java.math.BigDecimal;

public record Order(String id, String customer, BigDecimal total) {
}
JAVA

cat >"$package_dir/OrderRepository.java" <<'JAVA'
package com.acme.order;

import java.util.Optional;

public interface OrderRepository {

    Optional<Order> findById(String id);
}
JAVA

printf '# acme-shop\n\nA small demo project.\n' >"$DEMO_PROJECT/README.md"

# Without the tmux variables: a window key of the editor must not reach the tmux session of this shell.
cd "$demo_dir"
env -u TMUX -u TMUX_PANE vhs demo.tape

# State files that the editor wrote for the demo folder: the session of persistence.nvim and the undo
# files of the demo files (named with the path), and the list of harpoon (named with the SHA-256 of
# the path).
project_path="$(cd "$DEMO_PROJECT" && pwd -P)"
state_dir="${XDG_STATE_HOME:-$HOME/.local/state}/nvim"
data_dir="${XDG_DATA_HOME:-$HOME/.local/share}/nvim"
path_name="${project_path//\//%}"
path_hash="$(printf '%s' "$project_path" | { sha256sum 2>/dev/null || shasum -a 256; } | cut -d' ' -f1)"
rm -f "$state_dir/sessions/$path_name.vim" "$state_dir/undo/$path_name%"* "$data_dir/harpoon/$path_hash.json"
