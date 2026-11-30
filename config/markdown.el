;;; $DOOMDIR/config/markdown.el -*- lexical-binding: t; -*-
;; Markdown live preview inside Emacs. Loaded from config.el; its code is in
;; config/markdown/.

;; ====== VARIABLES ======

;; MARKDOWN
;; Live preview inside Emacs (GUI, xwidget WebKit): re-renders as you type and
;; scrolls to the cursor line. pandoc's `sourcepos' tags each element with its
;; source line (data-pos="L:C-L:C"), which the scroll script uses.
;; IN THE FILE'S PANE (config/emacs/attached.el)
;; The preview is part of the file's pane, not a pane of its own: on the
;; file's right when the pane is wide enough for both
;; (`+my/markdown-preview-min-width' columns each), else below it, each half
;; the pane. It follows the file: another tab in the pane hides it, the
;; file's tab back shows it again; the pane resized (a pane closed beside it,
;; the sidebar, the frame), it goes beside or below again; it closes with the
;; file's window. Closing its own window (SPC w d in it) hides it: SPC m p
;; shows it again. No tab line: q or SPC m p closes it.
;; It's a WebKit page (config/webkit.el), following the cursor; it opens
;; without a white flash; links to files open them in Emacs, in the file's
;; pane, other links in the browser, links to a heading (#install) scroll
;; there. In it, j / k, C-d / C-u, C-f / C-b, gg / G scroll, y or Cmd+C
;; (Linux: Ctrl+Shift+C) copies the selected text, q closes it (as SPC m p).
;; Terminal, or an Emacs without xwidgets (most Linux distributions'): falls
;; back to markdown-mode's eww preview (updates on save).
;; PREVIEW NOTICE
;; A Markdown file opens with a notice at the top (config/banner.el) offering
;; the live preview: its button opens it, or shows it again if its window was
;; closed, and does nothing more while it's on screen. Closed by its ✕, it
;; doesn't come back for that buffer. Only where the live preview works (GUI,
;; xwidgets, pandoc), and for files.
;; SPC m p closes the preview when it's on screen, else shows it (as the
;; notice's button). While the preview is on screen the notice is hidden;
;; closed (SPC m p, q, its window closed), the notice is back, unless it was
;; dismissed with its ✕.
;; TOOLBAR (markdown/toolbar.el)
;; The preview's header line: Dark (the PDF viewer's button: a crescent, lit
;; while the page is dark; again, light), Browser (SPC m P), Export PDF
;; (below; "Exporting…" meanwhile) and ✕ (closes it, as q). In a narrow pane
;; its buttons show their icons only. `+my/markdown-preview-toolbar' nil:
;; none.
;; LIGHT OR DARK
;; The page's look follows the theme's (dark beside a dark theme). Dark (the
;; toolbar, d in the preview) turns every preview dark or light, for the
;; session; the theme's look again follows the theme. Mermaid diagrams take
;; the theme's colours on a page of the theme's look, Mermaid's own light or
;; dark theme on the other.
;; EXPORT TO PDF (markdown/pdf.el)
;; SPC m e (e in the preview, the toolbar's Export PDF) writes the file as a
;; PDF, as the preview shows it, beside it (FILE.pdf; asked before replacing
;; one; C-u asks where), in the background, then opens it. GitHub's light look
;; (`+my/markdown-pdf-look'), Mermaid diagrams drawn, code highlighted,
;; alerts, math, images; nothing cut in two at a page's end, a heading kept
;; with what follows; page numbers; an outline from the headings; links kept;
;; A4 (`+my/markdown-pdf-paper'). Printed by mermaid-cli's headless Chrome
;; (what draws Mermaid files), with pandoc: no WebKit needed (a terminal too).
;; IN THE BROWSER
;; SPC m P opens the live preview's page in the browser: the same look,
;; diagrams, alerts, math and code; needs pandoc only (not WebKit). Written to
;; a file of its own for each Markdown buffer, deleted as Emacs exits.
(defvar +my/markdown-preview-notice t
  "Offer the live preview in a notice when a Markdown file opens.")

(defvar +my/markdown-preview-toolbar t
  "Show the toolbar in the live preview's header line (see above).")

(defvar +my/markdown-preview-look nil
  "The live preview's look: nil (the theme's), `light' or `dark' (see above).")

(defvar +my/markdown-pdf-look 'light
  "The exported PDF's look: `light', `dark' or `preview' (as the preview's).")

(defvar +my/markdown-pdf-paper "A4"
  "The exported PDF's paper: \"A4\", \"Letter\"... (Chrome's names).")

(defvar +my/markdown-pdf-timeout 60
  "Seconds an export to PDF may take before it's stopped.")

(defvar +my/markdown-preview-min-width 60
  "The fewest columns the Markdown file and its live preview get side by
side: in a pane narrower than twice this, the preview is below the file.")

;; MERMAID DIAGRAMS
;; ```mermaid blocks show as diagrams in the live preview, drawn by mermaid.js
;; (config/mermaid.el: downloaded once), in the theme's colours on the page's
;; background, redrawn as you edit them (only a block that changed), re-themed
;; with the page; one too wide for the pane scrolls sideways in its box; an
;; error shows Mermaid's message under the block's last drawing. In the
;; Markdown buffer a block stays text, coloured by mermaid-mode.

;; REFLOWED ON SCREEN
;; A file filled at 120 columns in a narrower pane wrapped raggedly (a short
;; row after each source line). In markdown-ts-mode, a paragraph's lines (a
;; list item's, a quote's) are shown as one line, wrapped at the pane's edge,
;; the following rows under the item's text; the file isn't changed. Hard
;; line breaks, code blocks, tables, headings are left as they are. In
;; config.el, (setq +my/markdown-reflow nil) turns it off.
(defvar +my/markdown-reflow t
  "Show a Markdown paragraph's lines as one, wrapped at the pane's edge.")

;; Hide marksman's false "Ambiguous link" warnings (see markdown/marksman.el).
(after! lsp-mode
  (setq lsp-diagnostic-filter #'+md--drop-false-link-warnings))

(defface +md-preview-toolbar-button '((t :inherit header-line))
  "A button of the live preview's toolbar.")

(defface +md-preview-toolbar-on '((t :inherit (font-lock-keyword-face header-line)))
  "The toolbar's Dark while the page is dark.")

(defface +md-preview-toolbar-off '((t :inherit (shadow header-line)))
  "A toolbar button that can't be used now (Exporting…).")

;; ====== KEY BINDINGS ======

;; Both maps: with +tree-sitter, .md files open in markdown-ts-mode.
(map! :after markdown-mode
      :map markdown-mode-map
      :localleader
      :desc "Live preview (in Emacs)" "p" #'+my/markdown-preview-toggle
      :desc "Preview in browser"      "P" #'+my/markdown-preview-browser
      :desc "Export to PDF"           "e" #'+my/markdown-export-pdf)

(map! :after markdown-ts-mode
      :map markdown-ts-mode-map
      :localleader
      :desc "Live preview (in Emacs)" "p" #'+my/markdown-preview-toggle
      :desc "Preview in browser"      "P" #'+my/markdown-preview-browser
      :desc "Export to PDF"           "e" #'+my/markdown-export-pdf)

;; The preview's pane (see above): keys of a WebKit page (config/webkit.el).
(defvar +md-preview-page-mode-map (make-sparse-keymap)
  "Keys of a Markdown preview's pane (see `+md-preview-page-mode').")

(map! :map +md-preview-page-mode-map
      ;; SPC b k: closed, as q (Doom's only closes a window only its buffer
      ;; goes in, as the preview's: it would be hidden, still on).
      [remap kill-current-buffer] #'+my/markdown-preview-quit
      "s-c"         #'+my/webkit-copy
      :nm "j"       #'+my/webkit-scroll-down
      :nm "k"       #'+my/webkit-scroll-up
      :nm "<down>"  #'+my/webkit-scroll-down
      :nm "<up>"    #'+my/webkit-scroll-up
      :nm "C-d"     #'+my/webkit-half-screen-down
      :nm "C-u"     #'+my/webkit-half-screen-up
      :nm "C-f"     #'+my/webkit-screen-down
      :nm "C-b"     #'+my/webkit-screen-up
      :nm "<next>"  #'+my/webkit-screen-down
      :nm "<prior>" #'+my/webkit-screen-up
      :nm "gg"      #'+my/webkit-top
      :nm "G"       #'+my/webkit-bottom
      :nm "<home>"  #'+my/webkit-top
      :nm "<end>"   #'+my/webkit-bottom
      :nm "y"       #'+my/webkit-copy
      :nm "d"       #'+my/markdown-preview-toggle-look
      :nm "e"       #'+my/markdown-export-pdf
      :gnm "q"      #'+my/markdown-preview-quit)

;; On Linux Ctrl+Shift+C copies (config/emacs.el, KEYS).
(map! :unless (+my/macos-p)
      :map +md-preview-page-mode-map
      :nm "C-S-c" #'+my/webkit-copy)

;; Clicks are WebKit's: Emacs only selects the window (config/webkit.el).
(+my/webkit-bind-clicks +md-preview-page-mode-map)

;; The pane starts in normal state, where its keys are.
(after! evil
  (evil-set-initial-state '+md-preview-page-mode 'normal))

;; ====== CODE ======

;; In config/markdown/, in this order: each part can use what the ones before
;; it define.
(load! "markdown/page")
(load! "markdown/mermaid")
(load! "markdown/preview")
(load! "markdown/browser")
(load! "markdown/pdf")
(load! "markdown/toolbar")
(load! "markdown/notice")
(load! "markdown/marksman")
(load! "markdown/reflow")
