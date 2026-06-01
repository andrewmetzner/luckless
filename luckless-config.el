;;; luckless-config.el — site configuration
;;; Copy this file and fill in your own values.
;;; Both gikoru.el and site-export.el load this automatically when present.

;; ── Site identity ─────────────────────────────────────────────────────────
(setq luckless-site-name        "my site")
(setq luckless-site-url         "https://example.com")
(setq luckless-site-description "A site about things.")
(setq luckless-blog-root        "/blog")   ; set "" if blog lives at /

;; ── Author / social ────────────────────────────────────────────────────────
(setq luckless-author-name      "Author")
(setq luckless-fediverse-handle "")        ; e.g. "@you@mastodon.social"
(setq luckless-fediverse-link   "")        ; e.g. "https://mastodon.social/@you"

;; ── Atom feed ─────────────────────────────────────────────────────────────
(setq gikoru-atom-title      (concat luckless-site-name " — blog"))
(setq gikoru-atom-author     luckless-author-name)
(setq gikoru-atom-author-uri (concat luckless-site-url luckless-blog-root "/"))
(setq gikoru-atom-id         (concat luckless-site-url luckless-blog-root "/"))
(setq gikoru-atom-alt        (concat luckless-site-url luckless-blog-root "/"))
(setq gikoru-atom-self       (concat luckless-site-url luckless-blog-root "/index.atom"))

;; ── Blog options ───────────────────────────────────────────────────────────
(setq gikoru-site-root       luckless-blog-root)
(setq gikoru-posts-per-page  10)
