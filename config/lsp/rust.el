;;; $DOOMDIR/config/lsp/rust.el -*- lexical-binding: t; -*-
;; Rust: rust-analyzer (rustic, :lang rust). Loaded from config/lsp.el.

;; CODE LENSES
;; "▶ Run" and implementations (rust-analyzer's own), and reference counts for
;; methods, types, traits and enum variants. The "Debug" lens needs a debugger
;; set up (dap), so it's off.
(setq lsp-rust-analyzer-lens-references-method-enable t
      lsp-rust-analyzer-lens-references-adt-enable t
      lsp-rust-analyzer-lens-references-trait-enable t
      lsp-rust-analyzer-lens-references-enum-variant-enable t
      lsp-rust-analyzer-lens-debug-enable nil)

;; CHECKS
;; On save, clippy instead of cargo check: its lints too, as diagnostics
;; (rustup component add clippy).
(setq lsp-rust-analyzer-cargo-watch-command "clippy")
