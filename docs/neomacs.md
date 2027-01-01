# Neomacs

[Neomacs](https://github.com/eval-exec/neomacs) is an editor compatible with Emacs that draws its text on the GPU. It
loads this same config, from the same Doom build. A few things are set differently in it; your usual Emacs keeps its
own.

## What differs

| | Emacs | Neomacs |
|---|---|---|
| Trackpad and mouse wheel | `ultra-scroll`; a wheel's notches glide | The built-in `pixel-scroll-precision-mode`, which neomacs runs faster. When steps come faster than neomacs redraws, it redraws before one whose place in the text it can't find; one still not found is skipped |
| `C-d`, `C-u`, `C-v`... | Animated (`good-scroll`) | At once |
| [Error stripe](editor.md#error-stripe) | An image | Rows of coloured text: neomacs shows a new image empty for a moment, so the stripe flashed |
| The stripe while you scroll | Drawn at most every 0.05 s | Drawn at each step, in step with the text |
| [Project sidebar](sidebar.md) | The row under the mouse is highlighted | It isn't: neomacs drops that highlight at each redraw, so a clicked row flashed. The current row still is |
| The bars at the left of each tab, of the mode line and of Dirvish's lines | Images | Coloured spaces that look the same: neomacs painted the images black |
| Dirvish's path line and status line, in a full frame | Each in a window as tall as the line | A few pixels taller: neomacs draws neither in a window with no room for text |
| A [tab](editor.md#tabs-per-window) under the mouse | In the current tab's colours | A little lighter than the current tab (darker in a light theme), the current one too: with the theme's own face, neomacs lost the highlight and the help between letters |
| The `×` that closes a tab | An image | A text `×`, about as wide: neomacs drew a box of another colour around the image |
| Answers from web pages ([drawings](drawings.md), PDF, HTML) | An event, handled when Emacs reads its input | Neomacs calls the function that waits for the answer itself |
| An [agent session](agent-shell.md)'s header | `➤` between the agent, its model, its mode... | `›`: with a character the font lacks, as `➤` in JetBrains Mono, neomacs drew the whole line in another font |
| [Results grid](database.md) | As tall as its rows at once | Made as tall as its rows a moment after it shows: neomacs knows the height of its header and mode line only once they're drawn |
| The initials of a [Telegram](telegram.md) chat without a picture | In the system's monospace font | In the editor's font: neomacs takes `monospace` for Courier, a serif one |
| Hex view (`M-x hexl-mode`) | Its own `hexl` program | The usual Emacs's, as neomacs ships none: it needs the usual Emacs installed |

`+my/smooth-scroll-idle` (0.5) is how many seconds after its last step a scroll in neomacs counts as over. Until then, the mode
line is drawn a few times a second only.

`+my/stripe-scroll-interval` is how many seconds at least pass between two drawings of the stripe during a scroll: 0 in
neomacs, 0.05 in Emacs. A value you set in [`.local/init.el`](local.md) counts in both.

A pane closed and brought back (`winner-undo`) is as it was in both: its tabs' order, its place as the main pane, its
size, what `q` does there. Neomacs by itself keeps only the window parameters in `window-persistent-parameters`, so the
config lists there those it needs. To keep one of yours:

```elisp
(add-to-list 'window-persistent-parameters '(my-parameter . t))
```

[`scripts/restart.sh`](restart.md) brings back the one that was running, or starts the one you used last.

## Telling them apart

`+my/neomacs-p` is non-nil in neomacs, and nil in Emacs. `config.el` sets it before it loads `.local/init.el`, so
[your own settings](local.md) can use it too. `emacs-version` is the same in both.

```elisp
;; .local/init.el
(when +my/neomacs-p
  (setq +my/features-off '(telegram email calendar)))   ; off in neomacs only
```

## A feature's own part

What a feature sets only for neomacs goes in `config/NAME/neomacs.el`. `config/NAME.el` loads it in neomacs only, so
the part itself checks nothing:

```elisp
;; config/NAME.el
(when +my/neomacs-p
  (load! "NAME/neomacs"))
```

- Add one when a feature needs something else in neomacs. A feature that works as it is has none.
- Code that only Emacs should run goes in a part of its own, loaded otherwise, as `config/editor/glide.el` is.
- Leave `init.el` and `packages.el` the same for both: they share one Doom build, so a `doom sync` for one would change
  the other.

Today `config/editor/neomacs.el` has the scrolling, the bars, Dirvish's two lines, the tabs' hover and close button, the
ligatures and the hex view, `config/stripe/neomacs.el` the stripe and the arrow of a cut line (moved clear of the
stripe, so it looks as in Emacs), `config/treemacs/neomacs.el` the sidebar's rows, `config/webkit/neomacs.el` the web
pages' answers, and `config/agent-shell/neomacs.el` the agent sessions' header. Those of `emacs`, `tiling`, `treemacs`,
`commit` and `merge` have the window parameters to keep. That of `emacs` also finds the closed windows, whose highlights
are then removed from the buffers they showed: neomacs doesn't list them itself. It fits the results grid's pane again
once it's drawn too, with `config/database/neomacs.el`. `config/telegram/neomacs.el` has the avatars' initials.
