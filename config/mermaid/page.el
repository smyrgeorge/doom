;;; $DOOMDIR/config/mermaid/page.el -*- lexical-binding: t; -*-
;; mermaid.js, and a page drawing a diagram with it. Loaded from
;; config/mermaid.el.

;; MERMAID.JS (see THE PREVIEW in config/mermaid.el)
(defun +my/mermaid--js-files ()
  "mermaid.js's files, as `+my/webkit-install' takes them."
  (list (list "mermaid.min.js"
              (format "https://cdn.jsdelivr.net/npm/mermaid@%s/dist/mermaid.min.js" +my/mermaid-js-version)
              +my/mermaid-js-sha256)))

(defun +my/mermaid-js-installed-p ()
  "Non-nil if mermaid.js is in `+my/mermaid-js-dir'."
  (+my/webkit-installed-p (+my/mermaid--js-files) +my/mermaid-js-dir))

(defun +my/mermaid-js-install ()
  "Download mermaid.js into `+my/mermaid-js-dir', checking its SHA-256."
  (interactive)
  (+my/webkit-install "mermaid.js" +my/mermaid-js-version (+my/mermaid--js-files) +my/mermaid-js-dir))

(defun +my/mermaid-js-ensure ()
  "Non-nil if mermaid.js is there, downloaded now if need be."
  (or (+my/mermaid-js-installed-p)
      (condition-case err
          (progn (+my/mermaid-js-install) t)
        (error (message "No mermaid.js: %s" (error-message-string err))
               nil))))

(defun +my/mermaid-js-url ()
  "mermaid.js's file:// URL."
  (+my/webkit-file-url (expand-file-name "mermaid.min.js" +my/mermaid-js-dir)))

;; DRAWING IN A PAGE
;; A page's script (`mmd'): mermaid.js set up with the theme's config, a
;; diagram drawn into an element (or put there by the page's own function,
;; given the element and the SVG's text). A drawing asked while another is
;; under way: the last asked wins (one finishing late doesn't replace it).
;; Mermaid's message for an error: the element keeps what it showed.
(defconst +my/mermaid-page-js
  "window.mmd = (function () {
  var count = 0, latest = new WeakMap();
  function init(config) {
    mermaid.initialize(Object.assign({startOnLoad: false, securityLevel: 'strict',
                                      suppressErrorRendering: true}, config));
  }
  async function draw(element, source, put) {
    var id = 'mmd-' + (++count);
    latest.set(element, id);
    try {
      var result = await mermaid.render(id, source);
      if (latest.get(element) === id) {
        if (put) put(element, result.svg);
        else element.innerHTML = result.svg;
      }
      return null;
    } catch (e) {
      return String((e && e.message) || e);
    } finally {
      ['d' + id, id].forEach(function (left) {
        var node = document.getElementById(left);
        if (node && !element.contains(node)) node.remove();
      });
    }
  }
  return {init: init, draw: draw};
})();"
  "JavaScript drawing Mermaid in a page (see above).")

(defun +my/mermaid-page-colours ()
  "The page's colours, from the theme's faces: (BACKGROUND FOREGROUND ERROR)."
  (let ((frame (+my/mermaid--frame)))
    (list (or (+my/mermaid--face-colour 'default :background frame) "")
          (or (+my/mermaid--face-colour 'default :foreground frame) "")
          (or (+my/mermaid--face-colour 'error :foreground frame) ""))))

;; THE PREVIEW'S PAGE
;; The diagram as wide as its natural size, at most the pane's (fitted);
;; zoomed (+, -, 0) the fitted width times the zoom, the pane resized too,
;; scrolled both ways: wider than the pane, it's never shrunk back (a flex
;; item would be) nor centred past its left edge (auto margins centre only
;; what fits). A narrow pane's margins narrower. An error under it, the last
;; drawing kept. The page's colours the theme's: re-themed in place.
;; Zoomed, it keeps where it's scrolled to as it's drawn again (typed,
;; re-themed), resized or zoomed: the fitted width is worked out from its
;; natural size and its box's width, never by drawing it fitted a moment (the
;; page laid out so, a diagram wider than the pane, scrolled right, was back
;; at its left edge), and a new drawing comes in at its size. The box's width
;; exact (a fitted diagram is drawn a fraction of a pixel wide, clientWidth
;; rounds it: zoomed 2.4 times, it was more than a pixel off).
(defconst +my/mermaid--preview-js
  "var shown = null, zoom = 1;
function size(svg, room) {
  if (!('maxWidth' in svg.dataset)) svg.dataset.maxWidth = svg.style.maxWidth;
  if (zoom === 1) {
    svg.style.width = '';
    svg.style.maxWidth = svg.dataset.maxWidth;
    return;
  }
  var natural = parseFloat(svg.dataset.maxWidth) || svg.viewBox.baseVal.width;
  svg.style.maxWidth = 'none';
  svg.style.width = ((room > 0 ? Math.min(natural, room) : natural) * zoom) + 'px';
}
function room(box) { return box.getBoundingClientRect().width; }
function fit() {
  var box = document.getElementById('diagram'), svg = box.querySelector('svg');
  if (svg) size(svg, room(box));
}
function put(box, text) {
  var width = room(box);
  box.innerHTML = text;
  var svg = box.querySelector('svg');
  if (svg) size(svg, width);
}
addEventListener('resize', function () { if (zoom !== 1) fit(); });
async function show(source) {
  shown = source;
  var error = await mmd.draw(document.getElementById('diagram'), source, put);
  if (shown !== source) return;
  var box = document.getElementById('error');
  box.textContent = error || '';
  box.hidden = !error;
  document.title = error ? 'mmd error' : 'mmd drawn';
}
function zoomBy(factor) { zoom = factor ? Math.max(0.1, Math.min(10, zoom * factor)) : 1; fit(); }
function theme(config, background, foreground, error) {
  mmd.init(config);
  document.documentElement.style.background = background;
  document.documentElement.style.color = foreground;
  document.getElementById('error').style.color = error;
  if (shown !== null) show(shown);
}"
  "The preview page's own script (see above).")

(defconst +my/mermaid--preview-template
  "<!doctype html>
<html><head><meta charset=\"utf-8\">
<title>mmd</title>
<style>
html{background:%b;color:%f}
body{margin:0;padding:min(24px,4vw);font-family:%F}
#diagram{display:flex}
#diagram svg{flex:none;margin:0 auto;max-width:100%%;height:auto}
#error{color:%e;font:12px monospace;white-space:pre-wrap;margin:16px 0 0}
</style>
<script src=\"%m\"></script>
<script>%j
%p</script>
</head><body><div id=\"diagram\"></div><pre id=\"error\" hidden></pre>
<script>mmd.init(%c); show(%s);</script>
</body></html>
"
  "The preview's page, for `format-spec': %b %f %e the background, text and
error colours, %F the font, %m mermaid.js's URL, %j its drawing script, %p
the preview's, %c the theme's config (JSON), %s the diagram (JSON).")

(defun +my/mermaid-page-json (json)
  "JSON (a string of it) to put in a page's script: a </script> in it doesn't
end the script."
  (replace-regexp-in-string "</" "<\\/" json t t))

(defun +my/mermaid-preview-page (source)
  "The preview's page drawing SOURCE (see above)."
  (pcase-let ((`(,background ,foreground ,error) (+my/mermaid-page-colours)))
    (format-spec +my/mermaid--preview-template
                 `((?b . ,background) (?f . ,foreground) (?e . ,error)
                   (?F . ,(or (alist-get 'fontFamily (alist-get 'themeVariables (+my/mermaid-config)))
                              "monospace"))
                   (?m . ,(+my/mermaid-js-url))
                   (?j . ,+my/mermaid-page-js)
                   (?p . ,+my/mermaid--preview-js)
                   (?c . ,(+my/mermaid-page-json (+my/mermaid-theme-json)))
                   (?s . ,(+my/mermaid-page-json (json-encode source)))))))

(defun +my/mermaid-preview-show-script (source)
  "JavaScript drawing SOURCE in a preview's page."
  (format "show(%s);" (+my/mermaid-page-json (json-encode source))))

(defun +my/mermaid-preview-theme-script ()
  "JavaScript giving a preview's page the theme's colours."
  (pcase-let ((`(,background ,foreground ,error) (+my/mermaid-page-colours)))
    (format "theme(%s, %s, %s, %s);" (+my/mermaid-page-json (+my/mermaid-theme-json))
            (json-encode background) (json-encode foreground) (json-encode error))))
