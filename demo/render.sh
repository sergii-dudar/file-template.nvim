#!/usr/bin/env bash
# Render demo/demo.gif with VHS (https://github.com/charmbracelet/vhs; `brew install vhs`).
#
# The tape runs the Neovim of this machine with its real config, so it needs this plugin, LuaSnip and
# Neo-tree. The demo project is a throwaway folder, built again at each run. Its path shows in the tree
# of the demo, so keep it short: set DEMO_PROJECT to change it (the folder name must be `acme-shop`).
set -euo pipefail

demo_dir="$(cd "$(dirname "$0")" && pwd)"
export DEMO_PROJECT="${DEMO_PROJECT:-/tmp/acme-shop}"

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

cd "$demo_dir"
vhs demo.tape

# persistence.nvim can save a session for the demo folder: remove it
project_path="$(cd "$DEMO_PROJECT" && pwd -P)"
rm -f "${XDG_STATE_HOME:-$HOME/.local/state}/nvim/sessions/${project_path//\//%}.vim"
