# Markdown

A live preview of a Markdown file in its pane, in GitHub's look. It's updated as you type and follows the cursor. Try
it: `M-x +my/example-markdown`.

![A README beside its live preview](../examples/markdown.png)

| Key | Action |
|---|---|
| `SPC m p` | Open the live preview, or close it when it's on screen |
| `SPC m P` | Open the same page in the browser |
| `SPC m e` | Export the file to PDF, beside it (`C-u`: asks where) |

- The preview is part of the file's pane: on the file's right when the pane is wide enough for both, else below it.
- It follows the file. Another tab in the pane hides it, and the file's tab brings it back. It closes with the file's
  pane.
- When the pane is resized (a pane beside it closed, the sidebar opened), the preview moves beside or below the file
  again.
- Where the live preview works, the notice at the top of a Markdown file has an **Open preview** button. It opens the
  preview, or shows it again if its window was closed (`SPC w d` in it). The notice hides while the preview is shown,
  and comes back once it's closed, unless you closed the notice with its ✕.
- Links to files open them in Emacs, as a tab in the file's pane.
- The preview needs `pandoc` (any version: Debian's and Ubuntu's too) and an Emacs with xwidgets (WebKit; see
  [PDFs](pdf.md)).
- Without xwidgets, or in a terminal, `SPC m p` opens markdown-mode's own preview (eww), updated on save.

## In the preview

A toolbar at the top of the preview: the PDF viewer's dark button (a crescent, lit while the page is dark), **Browser**,
**Export PDF** and ✕ to close it. In a narrow pane its buttons show their icons only.

| macOS | Linux | Action |
|---|---|---|
| `j` / `k`, `C-d` / `C-u`, `C-f` / `C-b`, `gg` / `G` | the same | Scroll |
| `y`, `Cmd+C` | `y`, `Ctrl+Shift+C` | Copy the selection |
| `d` | `d` | A light page, or a dark one |
| `e` | `e` | Export to PDF |
| `q`, `SPC b k` | `q`, `SPC b k` | Close it |

- The page is dark beside a dark theme, light beside a light one. The dark button (`d`) turns every preview dark or
  light, for the session. Back to the theme's look, it follows the theme again.
- On a page whose look isn't the theme's, Mermaid diagrams are in Mermaid's own light or dark colours.

## Export to PDF

`SPC m e` (`e` in the preview, its toolbar's **Export PDF**) writes the file as a PDF beside it, as the preview shows it,
then opens it. Emacs doesn't wait while it's written.

- GitHub's light look, whatever the theme, with diagrams, highlighted code, alerts, math and the file's images.
- Nothing is cut in two at a page's end (code blocks, tables, diagrams, images), and a heading stays with what follows.
- Page numbers, an outline from the headings, links you can click.
- It asks before replacing a PDF. `C-u SPC m e` asks where to write it.
- It needs `pandoc` and mermaid-cli (`mmdc`, whose headless Chrome prints it), not WebKit: it works in a terminal too.

## In the browser

`SPC m P` opens the same page in the browser. It has the same look, diagrams, alerts, math and highlighted code, with
the file's images and links. Pressed again, it writes the page anew from the file as it is now.

- It needs only `pandoc`, not WebKit.
- Without `pandoc`, `SPC m P` opens markdown-mode's own preview.

## Mermaid diagrams

```` ```mermaid ```` blocks show as diagrams in the preview, in the theme's colours ([Mermaid](mermaid.md)). They're
redrawn as you edit them.

- A diagram too wide for the pane scrolls sideways.
- A diagram with an error shows Mermaid's message under its last drawing.
- The browser's page draws them too. It uses mermaid.js from its CDN until the preview has downloaded it.

## Reflowed on screen

In a Markdown file, a paragraph's lines are shown as one line, wrapped at the pane's edge. So a file filled at a wider
column than its pane (this config's docs are filled at 120) wraps cleanly, not line by line. The file itself isn't
changed.

- A list item's and a quote's lines are joined too, the following rows lined up under the item's text.
- Hard line breaks (two trailing spaces, a backslash), code blocks, tables and headings are left as they are.
- Nothing changes while lines don't wrap.
- Line numbers show on a paragraph's first line only.

## Settings

| Setting | Default | What |
|---|---|---|
| `+my/markdown-reflow` | `t` | Show a paragraph's lines as one, wrapped at the pane's edge |
| `+my/markdown-preview-notice` | `t` | Offer the live preview in a notice when a Markdown file opens |
| `+my/markdown-preview-min-width` | `60` | The fewest columns the file and its preview get side by side: in a narrower pane, the preview is below the file |
| `+my/markdown-preview-toolbar` | `t` | Show the toolbar at the top of the preview |
| `+my/markdown-preview-look` | `nil` | The preview's look: `nil` (the theme's), `light` or `dark` |
| `+my/markdown-pdf-look` | `'light` | The PDF's look: `light`, `dark` or `preview` (as the preview shows it) |
| `+my/markdown-pdf-paper` | `"A4"` | The PDF's paper: `"A4"`, `"Letter"`... |
| `+my/markdown-pdf-timeout` | `60` | Seconds an export may take before it's stopped |

Set them in `config.el`: `(setq +my/markdown-reflow nil)` turns reflowing off.
