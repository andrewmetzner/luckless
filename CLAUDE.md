# luckless — Claude context

Static site generator in Emacs Lisp. No build system beyond `make` and `emacs --batch`.

## Build

```sh
make all          # static + site + blog
make site         # pages/*.org → out/
make blog         # posts/*.org → out/blog/
make catswithsicp # generate catswithsicp page from images
make static       # rsync CSS/images to out/
make clean        # rm -rf out/
```

## Key files

| file | purpose |
|------|---------|
| `site-export.el` | exports `pages/` org files → `out/` HTML |
| `gikoru.el` | exports `posts/` org files → `out/blog/` HTML + Atom feed |
| `luckless-config.el` | user config (site name, URL, author, etc.) — loaded by both .el files |
| `merge/site/` | `head.org`, `header.org`, `footer.org` — site HTML templates |
| `merge/blog/` | `head.org`, `header.org`, `footer.org` — blog HTML templates |

## Export mechanics

Both `site-export.el` and `gikoru.el` use **body-only** export:
- `(org-html-export-to-html nil nil nil t)` — the 4th `t` = body-only mode
- Templates in `merge/` provide the full HTML wrapper (`<html>`, `<head>`, `<body>`)
- Org only emits the inner content; templates are concatenated around it

`site-export.el` exports body-only via a temp `.org` file that inlines head+header+body+footer.
`gikoru.el` does the same for individual post pages, plus generates index, archive, and Atom feed.

## Page format

```org
#+TITLE: page title

#+BEGIN_EXPORT html
<div class="page-content">
  content here
</div>
#+END_EXPORT
```

Old-format files (with `#+HTML_HEAD:` lines) are stripped of that boilerplate at export time by `site--strip-boilerplate`.

## Post format

```org
#+POST-TITLE: post title
#+TIME: 2024-06-01T12:00:00+00:00
#+PUBLIC: YES

body in org-mode.
```

Optional headers:
```org
#+TAGS: #tag1 #tag2
#+PROTECTED: YES
#+PASSWORD: secret
#+PASSWORD-HINT: hint for readers
```

Posts missing `#+PUBLIC: YES` are ignored — this is intentional draft support. Tags and Atom feed are only generated if at least one public post exists. The `pg/` directory (for standalone blog pages) is optional; if absent, `gikoru--export-pg` skips silently.

## Password protection

Build-time (`gikoru.el`):
1. `(org-export-as 'html nil nil t)` — export body to string
2. `(base64-encode-string (encode-coding-string html 'utf-8) t)` — base64 encode
3. `(secure-hash 'sha256 password)` — hash the password

Client-side (JS embedded in page):
1. `crypto.subtle.digest('SHA-256', ...)` — hash entered password
2. compare hex to `data-hash` attribute
3. if match, `atob(data-b64)` and replace the lock div

## Template substitution

`%TITLE%` in `merge/*/head.org` is replaced with the page/post title at build time.
`merge/blog/head.org` also substitutes `%DESCRIPTION%` for post meta descriptions.

## Configuration variables (luckless-config.el)

All `gikoru-` variables are `defvar` so `luckless-config.el` can override them before they're used.
`luckless-config.el` is loaded by both `site-export.el` and `gikoru.el` if present in the project root.

## Recommended Emacs config

Minimal setup that lets the user run builds from any buffer via `M-x luckless-build`:

```elisp
(defvar luckless-dir "/path/to/luckless")  ; ← set to the repo root

(defun luckless--run (target)
  (let ((default-directory luckless-dir))
    (compile (format "make %s" target))))

(defun luckless-build (target)
  "Run a luckless build target. Main M-x entry point."
  (interactive
   (list (completing-read "Build: "
          '("all" "static" "site" "blog" "catswithsicp" "clean") nil t)))
  (cond
   ((string= target "clean")
    (when (yes-or-no-p "Delete out/? ")
      (luckless--run "clean")))
   (t (luckless--run target))))
```

For per-directory compile defaults, add `luckless/.dir-locals.el`:
```elisp
((nil . ((compile-command . "make all"))))
```

The design intent is **no keybindings** — `M-x luckless-build` with completing-read is the only interface.

## CSS theming

Blog CSS (`static/blog/css/style.css`) uses CSS custom properties throughout. Users can theme by overriding variables in `merge/blog/head.org`:

```html
<style>
:root {
  --color-bg:      #0d1117;
  --color-accent:  #58a6ff;
  --font-body:     Georgia, serif;
}
</style>
```

No CSS file edits needed for basic theming.

## catswithsicp

`(site-export-catswithsicp)` in `site-export.el`:
- reads images from `pages/catswithsicp/image/`
- sorts by modification time (newest first)
- copies images to `out/catswithsicp/image/`
- generates `out/catswithsicp/index.html` and `out/catswithsicp/index.atom`
- drop new images in the directory and rerun `make catswithsicp`
