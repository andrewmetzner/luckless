;;; site-export.el — luckless static site page exporter  -*- lexical-binding: t -*-
;;; Usage:
;;;   emacs --batch -l site-export.el --eval "(site-export)"
;;;   emacs --batch -l site-export.el --eval "(site-export-catswithsicp)"
;;;
;;; pages/          → org source files for static pages
;;; merge/site/     → head.org (%TITLE%), header.org, footer.org
;;; out/            → generated HTML (mirrors pages/ directory structure)

(require 'org)

;;; ── Paths ────────────────────────────────────────────────────────────────────

(defvar site-base-dir
  (file-truename (file-name-directory (or load-file-name buffer-file-name)))
  "Root of luckless (where this file lives).")

(defvar site-pages-dir (expand-file-name "pages/" site-base-dir))
(defvar site-out-dir   (expand-file-name "out/"   site-base-dir))
(defvar site-merge-dir (expand-file-name "merge/site/" site-base-dir))

;;; ── Load user config if present ─────────────────────────────────────────────

(let ((cfg (expand-file-name "luckless-config.el" site-base-dir)))
  (when (file-exists-p cfg) (load cfg)))

;;; ── Helpers ──────────────────────────────────────────────────────────────────

(defun site--read-template (filename)
  (with-temp-buffer
    (insert-file-contents (expand-file-name filename site-merge-dir))
    (buffer-string)))

(defun site--extract-title (file)
  (with-temp-buffer
    (insert-file-contents file)
    (goto-char (point-min))
    (if (re-search-forward "^#\\+TITLE:[ \t]*\\(.+\\)" nil t)
        (string-trim (match-string-no-properties 1))
      (file-name-base file))))

(defun site--strip-boilerplate (content)
  "Remove old-style #+HTML_HEAD:, #+LANGUAGE:, toc:nil #+OPTIONS: lines."
  (with-temp-buffer
    (insert content)
    (goto-char (point-min))
    (while (re-search-forward "^#\\+HTML_HEAD:.*\n" nil t) (replace-match ""))
    (goto-char (point-min))
    (while (re-search-forward "^#\\+LANGUAGE:.*\n"  nil t) (replace-match ""))
    (goto-char (point-min))
    (while (re-search-forward "^#\\+OPTIONS:.*\\btoc:nil\\b.*\n" nil t) (replace-match ""))
    (buffer-string)))

(defun site--merge (body page-title)
  (let* ((head   (replace-regexp-in-string
                  "%TITLE%" (regexp-quote page-title)
                  (site--read-template "head.org") t t))
         (header (site--read-template "header.org"))
         (footer (site--read-template "footer.org")))
    (concat head "\n" header "\n" body "\n" footer)))

;;; ── Per-file export ──────────────────────────────────────────────────────────

(defun site--export-file (src-org out-html)
  "Export SRC-ORG → OUT-HTML via merge/site/ templates."
  (let* ((title   (site--extract-title src-org))
         (body    (site--strip-boilerplate
                   (with-temp-buffer
                     (insert-file-contents src-org)
                     (buffer-string))))
         (merged  (site--merge body title))
         (dir     (file-name-directory out-html))
         (base    (file-name-base src-org))
         (tmp-org  (expand-file-name (concat base "--tmp.org")  dir))
         (tmp-html (expand-file-name (concat base "--tmp.html") dir)))
    (make-directory dir t)
    (message "  page  %s" (file-relative-name src-org site-base-dir))
    (with-temp-file tmp-org (insert merged))
    (unwind-protect
        (with-current-buffer (find-file-noselect tmp-org)
          (org-html-export-to-html nil nil nil t)
          (kill-buffer))
      (when (file-exists-p tmp-org) (delete-file tmp-org)))
    (when (file-exists-p tmp-html)
      (rename-file tmp-html out-html t))))

;;; ── Main export ──────────────────────────────────────────────────────────────

(defun site-export ()
  "Export all pages/*.org → out/ using merge/site/ templates."
  (interactive)
  (let ((files (directory-files-recursively site-pages-dir "\\.org$")))
    (dolist (src files)
      (unless (or (string-match-p "/catswithsicp/" src)
                  (string-match-p "~$" src)
                  (string-match-p "--tmp\\.org$" src))
        (let* ((rel (file-relative-name src site-pages-dir))
               (out (expand-file-name
                     (concat (file-name-sans-extension rel) ".html")
                     site-out-dir)))
          (site--export-file src out))))
    (message "  site done")))

;;; ── catswithsicp builder ─────────────────────────────────────────────────────

(defun site-export-catswithsicp ()
  "Generate catswithsicp/index.html + index.atom from pages/catswithsicp/image/*.
Drop new photos in that directory and rerun to update the page."
  (interactive)
  (let* ((img-dir  (expand-file-name "pages/catswithsicp/image/" site-base-dir))
         (out-dir  (expand-file-name "catswithsicp/" site-out-dir))
         (out-html (expand-file-name "index.html"  out-dir))
         (out-atom (expand-file-name "index.atom"  out-dir))
         (out-imgs (expand-file-name "image/"      out-dir))
         (images   (when (file-directory-p img-dir)
                     (sort (directory-files img-dir nil
                             "\\.\\(jpg\\|jpeg\\|png\\|webp\\|gif\\)$" t)
                           (lambda (a b)
                             (time-less-p
                              (file-attribute-modification-time
                               (file-attributes (expand-file-name b img-dir)))
                              (file-attribute-modification-time
                               (file-attributes (expand-file-name a img-dir)))))))))
    (message "  catswithsicp  %d images" (length images))
    (make-directory out-dir  t)
    (make-directory out-imgs t)
    (dolist (img images)
      (copy-file (expand-file-name img img-dir)
                 (expand-file-name img out-imgs) t))
    (let* ((img-tags (mapconcat (lambda (i)
                                  (format "<img src=\"/catswithsicp/image/%s\" alt=\"\">" i))
                                images "\n"))
           (body (concat "#+TITLE: cats with sicp\n\n"
                         "#+BEGIN_EXPORT html\n"
                         "<div class=\"pixel-frame\">\n"
                         "<header class=\"main-header\">\n"
                         "  <a href=\"/\" class=\"header-logo\"></a>\n"
                         "</header>\n"
                         "<h2>CATS WITH SICP</h2>\n"
                         "<div class=\"cats-spam\">CATS WITH SICP CATS WITH SICP</div><br>\n"
                         img-tags "\n"
                         "#+END_EXPORT\n"))
           (merged (site--merge body "cats with sicp"))
           (tmp-o  (expand-file-name "cats-tmp.org"  out-dir))
           (tmp-h  (expand-file-name "cats-tmp.html" out-dir)))
      (with-temp-file tmp-o (insert merged))
      (unwind-protect
          (with-current-buffer (find-file-noselect tmp-o)
            (org-html-export-to-html nil nil nil t)
            (kill-buffer))
        (when (file-exists-p tmp-o) (delete-file tmp-o)))
      (when (file-exists-p tmp-h) (rename-file tmp-h out-html t)))
    ;; Atom feed
    (with-temp-file out-atom
      (insert "<?xml version=\"1.0\" encoding=\"utf-8\"?>\n<feed xmlns=\"http://www.w3.org/2005/Atom\">\n")
      (insert "  <title>cats with sicp</title>\n")
      (insert "  <link href=\"https://example.com/catswithsicp/\"/>\n")
      (insert (format "  <updated>%s</updated>\n"
                      (format-time-string "%Y-%m-%dT%H:%M:%SZ" nil t)))
      (dolist (img (seq-take images 15))
        (let ((mt (format-time-string "%Y-%m-%dT%H:%M:%SZ"
                                      (file-attribute-modification-time
                                       (file-attributes (expand-file-name img img-dir))) t)))
          (insert (format "  <entry><title>%s</title>\n" img))
          (insert (format "    <link href=\"https://example.com/catswithsicp/image/%s\"/>\n" img))
          (insert (format "    <id>https://example.com/catswithsicp/image/%s</id>\n" img))
          (insert (format "    <updated>%s</updated>\n" mt))
          (insert (format "    <content type=\"html\"><![CDATA[<img src=\"https://example.com/catswithsicp/image/%s\">]]></content>\n" img))
          (insert "  </entry>\n")))
      (insert "</feed>\n"))
    (message "  catswithsicp done → %s" out-dir)))
