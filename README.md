# luckless

A minimal static site generator written in Emacs Lisp. Uses org-mode for authoring and produces plain HTML from modular templates. No dependencies beyond Emacs and org-mode.

## Features

- Static pages from org-mode files in `pages/`
- Blog with post list, archive, and Atom feed via `gikoru.el`
- Password-protected posts (client-side, no server needed)
- Modular HTML templates in `merge/`
- Single `make all` to build everything

## Setup

1. Clone the repo
2. Copy and edit `luckless-config.el` with your site details
3. Edit or replace the sample content in `pages/` and `posts/`
4. Customize `merge/` templates and `static/css/style.css`
5. Run `make all`
6. Deploy the contents of `out/` to any static host

## Configuration

Edit `luckless-config.el`:

```elisp
(setq luckless-site-name        "my site")
(setq luckless-site-url         "https://example.com")
(setq luckless-site-description "A site about things.")
(setq luckless-blog-root        "/blog")

(setq luckless-author-name      "Your Name")
(setq luckless-fediverse-handle "")  ; e.g. "@you@mastodon.social"
(setq luckless-fediverse-link   "")
```

## Directory structure

```
luckless/
├── luckless-config.el   ← your site configuration
├── site-export.el       ← static page builder
├── gikoru.el            ← blog builder
├── Makefile
├── merge/
│   ├── site/            ← head.org, header.org, footer.org (site templates)
│   └── blog/            ← head.org, header.org, footer.org (blog templates)
├── pages/               ← org source files for static pages
│   └── catswithsicp/image/  ← drop images here; page auto-generates
├── posts/               ← org source files for blog posts
├── static/              ← CSS, images, other assets
│   ├── css/style.css
│   └── blog/css/style.css
└── out/                 ← generated HTML (deploy this)
```

## Writing pages

Add `.org` files to `pages/`. Subdirectories mirror to `out/`.

```org
#+TITLE: page title

#+BEGIN_EXPORT html
<div class="page-content">
  <h1>page title</h1>
  <p>your content here</p>
</div>
#+END_EXPORT
```

Run `make site` to rebuild pages.

## Writing blog posts

Add `.org` files to `posts/`. The required headers are:

```org
#+POST-TITLE: post title
#+TIME: 2024-06-01T12:00:00+00:00
#+PUBLIC: YES

post body in org-mode format.
```

Optional headers:

```org
#+TAGS: #tag1 #tag2
```

Posts without `#+PUBLIC: YES` are treated as drafts and excluded from all output. Run `make blog` to rebuild.

## Password-protected posts

Add these headers to any post:

```org
#+PROTECTED: YES
#+PASSWORD: your-password
#+PASSWORD-HINT: optional hint for readers
```

At build time, the post body is base64-encoded and a SHA-256 hash of the password is embedded in the HTML. The password is verified entirely in the browser using the Web Crypto API — nothing is sent to a server.

## Make targets

| target          | description                                      |
|-----------------|--------------------------------------------------|
| `make all`      | static + site + blog                             |
| `make static`   | copy CSS/images to out/                          |
| `make site`     | export pages/*.org → out/                        |
| `make blog`     | export posts/*.org → out/blog/                   |
| `make catswithsicp` | generate catswithsicp page from images       |
| `make clean`    | delete out/                                      |

## Emacs integration

Add to your `init.el` or `config.org` src block:

```elisp
(defvar luckless-dir "/path/to/luckless")  ; ← change this

(defun luckless--run (target)
  "Run make TARGET in luckless-dir via compile."
  (let ((default-directory luckless-dir))
    (compile (format "make %s" target))))

(defun luckless-build (target)
  "Run a luckless build target with completion. Main entry point."
  (interactive
   (list (completing-read "Build: "
          '("all" "static" "site" "blog" "catswithsicp" "clean") nil t)))
  (cond
   ((string= target "clean")
    (when (yes-or-no-p "Delete out/? ")
      (luckless--run "clean")))
   (t (luckless--run target))))
```

Then `M-x luckless-build RET all RET` rebuilds everything. No keybindings needed — the completing-read prompt is fast enough.

If you want per-project `C-c C-c` compilation, drop a `.dir-locals.el` in the repo root:

```elisp
((nil . ((compile-command . "make all"))))
```

Then `M-x compile` in any file under the directory will default to `make all`.

For org-mode users who want to trigger a build while editing a post or page, you can use `M-x luckless-build` from any buffer — it does not require you to be in the luckless directory.

## Requirements

- Emacs 28+ with org-mode
- `rsync` (for `make static`)
- Any static file host for deployment
