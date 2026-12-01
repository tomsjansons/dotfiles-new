# Patched zellij session-manager

`session-manager.wasm` is zellij's built-in session-manager plugin (v0.46.1)
with `session-manager-ctrl-pn.patch` applied, so Ctrl+P / Ctrl+N move the
selection up / down in the session list and the inbox.

Rebuild after a zellij upgrade:

    git clone --depth 1 --branch vX.Y.Z https://github.com/zellij-org/zellij.git
    cd zellij && git apply ~/.dotfiles/.config/zellij/plugins/session-manager-ctrl-pn.patch
    cd default-plugins/session-manager && cargo build --release
    cp ../../target/wasm32-wasip1/release/session-manager.wasm ~/.dotfiles/.config/zellij/plugins/
