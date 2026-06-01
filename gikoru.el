;;; gikoru.el — luckless blog generator  -*- lexical-binding: t -*-
;;; Usage: emacs --batch -l gikoru.el --eval "(gikoru)"
;;;
;;; Customise by editing luckless-config.el (loaded automatically when present).
;;;
;;; Post format (posts/*.org):
;;;   #+POST-TITLE: My Post
;;;   #+TIME: 2026-01-01T12:00:00-05:00
;;;   #+TAGS: #tag1 #tag2
;;;   #+PUBLIC: YES
;;;   ;; Optional password protection:
;;;   #+PROTECTED: YES
;;;   #+PASSWORD: secret
;;;   #+PASSWORD-HINT: the name of this software

(require 'org)
(require 'ox-html)
(require 'cl-lib)

;;; ── Directory paths ─────────────────────────────────────────────────────────
;; These are set relative to the directory gikoru.el is loaded from.
;; Override them in luckless-config.el if needed.

(defvar gikoru-base-dir         "./")
(defvar gikoru-merge-dir        (expand-file-name "merge/blog"  gikoru-base-dir))
(defvar gikoru-pg-dir           (expand-file-name "pg"          gikoru-base-dir))
(defvar gikoru-posts-dir        (expand-file-name "posts"       gikoru-base-dir))
(defvar gikoru-static-dir       (expand-file-name "static/blog" gikoru-base-dir))
(defvar gikoru-output-dir       (expand-file-name "out/blog"    gikoru-base-dir))
(defvar gikoru-output-posts-dir (expand-file-name "posts"    gikoru-output-dir))
(defvar gikoru-output-archive-dir (expand-file-name "archive" gikoru-output-dir))
(defvar gikoru-output-tags-dir  (expand-file-name "tags"    gikoru-output-dir))
(defvar gikoru-atom-feed-file   (expand-file-name "index.atom" gikoru-output-dir))

;;; ── Site identity (override in luckless-config.el) ──────────────────────────

(defvar gikoru-site-root   "/blog"  "URL prefix for blog links (\"\" if blog is homepage).")
(defvar gikoru-posts-per-page 10)

(defvar gikoru-atom-title      "blog")
(defvar gikoru-atom-author     "author")
(defvar gikoru-atom-author-uri "https://example.com/blog/")
(defvar gikoru-atom-id         "https://example.com/blog/")
(defvar gikoru-atom-alt        "https://example.com/blog/")
(defvar gikoru-atom-self       "https://example.com/blog/index.atom")

;;; ── Load user config if present ─────────────────────────────────────────────

(let ((cfg (expand-file-name "luckless-config.el"
                             (file-name-directory (or load-file-name
                                                      (buffer-file-name)
                                                      default-directory)))))
  (when (file-exists-p cfg)
    (load cfg)))

;;; ── Style constants ─────────────────────────────────────────────────────────

(defvar gikoru-post-header-format
  "<p><small><time datetime=\"%s\">%s</time></small><br>\n<strong><u>%s</u></strong></p>\n")

(defvar gikoru-post-tag-links   "<p>:: %s</p>\n")
(defvar gikoru-post-html-wrapper-tag "main")
(defvar gikoru-index-title      "index")
(defvar gikoru-posts-per-page   10)

(defvar gikoru-list-style
  "#+BEGIN_EXPORT html\n<div class=\"post-item\">\n<small>%s</small>\n<a href=\"%s\">%s</a>\n</div>\n#+END_EXPORT")

(defvar gikoru-index-title-style
  "#+BEGIN_EXPORT html\n<p>> <strong><u>%s (%d / %d)</u></strong></p>\n#+END_EXPORT")

(defvar gikoru-tag-list-style
  "#+BEGIN_EXPORT html\n<div class=\"post-itemtag\">\n<a class=\"tag-item\" href=\"./%s/\">#%s</a>\n<small>(%d article%s)</small>\n</div>\n#+END_EXPORT")

(defvar gikoru-export-posts-header "#+BEGIN_EXPORT html\n%s#+END_EXPORT\n\n%s")

;;; ── LaTeX / MathJax ────────────────────────────────────────────────────────

(setq org-html-with-latex 'mathjax)
(setq org-html-mathjax-options
      '((path "https://cdn.jsdelivr.net/npm/mathjax@3/es5/tex-mml-chtml.js")))
(setq org-html-mathjax-template
      "<script>
MathJax = { tex: { inlineMath: [['$','$'],['\\\\(','\\\\)']], displayMath: [['$$','$$'],['\\\\[','\\\\]']] } };
</script>
<script id=\"MathJax-script\" async src=\"https://cdn.jsdelivr.net/npm/mathjax@3/es5/tex-mml-chtml.js\"></script>")

;;; ── Password lock constants ─────────────────────────────────────────────────

(defvar gikoru-lock-script
  "
<script>
var gikLock={unlock:async function(id){
  var el=document.getElementById('lock-'+id);
  var pw=document.getElementById('lock-pw-'+id).value;
  var err=document.getElementById('lock-err-'+id);
  if(!pw)return;
  var buf=await crypto.subtle.digest('SHA-256',new TextEncoder().encode(pw));
  var hex=Array.from(new Uint8Array(buf)).map(b=>b.toString(16).padStart(2,'0')).join('');
  if(hex===el.dataset.hash){
    var d=document.createElement('div');
    d.innerHTML=atob(el.dataset.b64);
    el.replaceWith(...Array.from(d.childNodes));
  }else{
    err.textContent='wrong password.';
    document.getElementById('lock-pw-'+id).value='';
  }
}};
</script>")

(defun gikoru--lock-gate (id hash b64 &optional hint)
  "Return the HTML lock-gate markup for a protected post."
  (format
   "<div class=\"luckless-lock\" id=\"lock-%s\" data-hash=\"%s\" data-b64=\"%s\">
  <div class=\"lock-ui\">
    <p class=\"lock-icon\">&#x1F512;</p>
    <p class=\"lock-label\">This post is password protected.</p>
    %s
    <div class=\"lock-inputs\">
      <input type=\"password\" id=\"lock-pw-%s\" placeholder=\"password\" autocomplete=\"off\">
      <button onclick=\"gikLock.unlock('%s')\">unlock</button>
    </div>
    <p class=\"lock-err\" id=\"lock-err-%s\"></p>
  </div>
</div>
<script>(function(){document.getElementById('lock-pw-%s').addEventListener('keydown',function(e){if(e.key==='Enter')gikLock.unlock('%s');});}());</script>"
   id hash b64
   (if (and hint (not (string-empty-p hint)))
       (format "<p class=\"lock-hint\"><small>hint: %s</small></p>" hint)
     "")
   id id id id id))

;;; ── Core helpers ────────────────────────────────────────────────────────────

(defun gikoru--read-file (file)
  (with-temp-buffer
    (insert-file-contents file)
    (buffer-string)))

(defun gikoru--merge-org-content (body-content &optional page-title)
  "Combine merge/blog/ templates + BODY-CONTENT into one exportable org string."
  (let* ((head   (gikoru--read-file (expand-file-name "head.org"   gikoru-merge-dir)))
         (header (gikoru--read-file (expand-file-name "header.org" gikoru-merge-dir)))
         (footer (gikoru--read-file (expand-file-name "footer.org" gikoru-merge-dir)))
         (title  (or page-title ""))
         (head-with-title (replace-regexp-in-string "%TITLE%" title head t t)))
    (concat head-with-title "\n" header "\n" body-content "\n" footer)))

;;; ── Post metadata ───────────────────────────────────────────────────────────

(defun gikoru--extract-post-meta (file)
  "Return a plist of post metadata from FILE, or nil if not public."
  (with-temp-buffer
    (insert-file-contents file)
    (let ((get (lambda (key)
                 (save-excursion
                   (goto-char (point-min))
                   (when (re-search-forward
                          (format "^#\\+%s:[ \t]*\\(.*\\)$" key) nil t)
                     (string-trim (match-string 1)))))))
      (let* ((raw-title (funcall get "POST-TITLE"))
             (title     (if (and raw-title (not (string-empty-p raw-title)))
                            raw-title "Untitled"))
             (time      (funcall get "TIME"))
             (section   (funcall get "SECTION"))
             (public    (let ((v (funcall get "PUBLIC")))
                          (and v (string= (upcase v) "YES"))))
             (protected (let ((v (funcall get "PROTECTED")))
                          (and v (string= (upcase v) "YES"))))
             (password  (funcall get "PASSWORD"))
             (pw-hint   (funcall get "PASSWORD-HINT"))
             (tags      (let ((raw (funcall get "TAGS")))
                          (when raw
                            (seq-filter #'identity
                                        (mapcar (lambda (t)
                                                  (let ((s (string-trim-left t "#")))
                                                    (unless (string-empty-p s) s)))
                                                (split-string raw "[ \t]+" t)))))))
        (when (and title time public)
          (list :title title :time time :section section :file file
                :public public :protected protected
                :password password :pw-hint pw-hint :tags tags))))))

;;; ── Time helpers ─────────────────────────────────────────────────────────────

(defun gikoru--format-post-header (title time)
  (format gikoru-post-header-format
          (or time "")
          (gikoru--format-readable-time time)
          (or title "Untitled")))

(defun gikoru--format-readable-time (iso)
  (when (and iso (string-match
                  "\\`\\([0-9]\\{4\\}-[0-9]\\{2\\}-[0-9]\\{2\\}\\)T\\([0-9]\\{2\\}:[0-9]\\{2\\}\\):[0-9]\\{2\\}\\([+-][0-9]\\{2\\}:[0-9]\\{2\\}\\)\\'" iso))
    (format "%s :: %s [UTC %s]"
            (match-string 1 iso) (match-string 2 iso) (match-string 3 iso))))

(defun gikoru--time-to-date (s)
  (when (and s (string-match "\\([0-9]\\{4\\}-[0-9]\\{2\\}-[0-9]\\{2\\}\\)" s))
    (match-string 1 s)))

(defun gikoru--sanitize-tag (tag)
  (replace-regexp-in-string "[^a-zA-Z0-9_-]" "-" (downcase tag)))

;;; ── Password protection helper ──────────────────────────────────────────────

(defun gikoru--encode-body-for-lock (org-body)
  "Export ORG-BODY to HTML fragment, then return base64-encoded UTF-8 string."
  (require 'ox-html)
  (let* ((html (with-temp-buffer
                 (insert org-body)
                 (org-export-as 'html nil nil t)))
         (encoded (base64-encode-string
                   (encode-coding-string html 'utf-8) t)))
    encoded))

;;; ── Post export ─────────────────────────────────────────────────────────────

(defun gikoru--export-posts ()
  "Export all public posts from `gikoru-posts-dir` to `gikoru-output-posts-dir`."
  (make-directory gikoru-output-posts-dir t)
  (dolist (orgfile (directory-files gikoru-posts-dir t "\\.org$"))
    (let ((meta (gikoru--extract-post-meta orgfile)))
      (when meta
        (let* ((title     (plist-get meta :title))
               (time      (plist-get meta :time))
               (tags      (plist-get meta :tags))
               (protected (plist-get meta :protected))
               (password  (plist-get meta :password))
               (pw-hint   (plist-get meta :pw-hint))
               (basename  (file-name-base orgfile))
               (tags-line (when tags
                            (format gikoru-post-tag-links
                                    (mapconcat
                                     (lambda (tag)
                                       (format "<a href=\"%s/tags/%s\">#%s</a>"
                                               gikoru-site-root
                                               (gikoru--sanitize-tag tag) tag))
                                     tags " "))))
               (header-html (gikoru--format-post-header title time))
               (raw-body    (gikoru--read-file orgfile))
               ;; Build post body — locked or plain
               (post-body
                (if (and protected password)
                    ;; Protected: encode body to HTML + lock gate
                    (let* ((b64  (gikoru--encode-body-for-lock raw-body))
                           (hash (secure-hash 'sha256 password))
                           (gate (gikoru--lock-gate basename hash b64 pw-hint)))
                      (concat "#+BEGIN_EXPORT html\n" gate "\n"
                              gikoru-lock-script "\n#+END_EXPORT\n"))
                  ;; Plain: normal body + tags
                  (concat
                   (format "#+BEGIN_EXPORT html\n<%s>\n#+END_EXPORT\n"
                           gikoru-post-html-wrapper-tag)
                   raw-body
                   (format "\n#+BEGIN_EXPORT html\n</%s>\n%s#+END_EXPORT\n"
                           gikoru-post-html-wrapper-tag
                           (or tags-line "")))))
               (enhanced  (format gikoru-export-posts-header header-html post-body))
               (merged-path (expand-file-name (concat basename "-merged.org")
                                              gikoru-output-posts-dir))
               (html-path   (expand-file-name (concat basename ".html")
                                              gikoru-output-posts-dir))
               (merged      (gikoru--merge-org-content enhanced title)))
          (with-temp-file merged-path (insert merged))
          (with-current-buffer (find-file-noselect merged-path)
            (org-html-export-to-html nil nil nil t)
            (rename-file (concat (file-name-sans-extension merged-path) ".html")
                         html-path t)
            (kill-buffer))
          (delete-file merged-path)
          (message "  post  %s" basename))))))

;;; ── Index / pagination ──────────────────────────────────────────────────────

(defun gikoru--render-pagination (current total base)
  "Return HTML pagination bar string."
  (if (= total 1) ""
    (let* ((prev (when (> current 1)
                   (if (= current 2) (concat base ".html")
                     (format "%s%d.html" base (1- current)))))
           (next (when (< current total)
                   (format "%s%d.html" base (1+ current)))))
      (concat "<nav class=\"pagination\">"
              (if prev (format "<a href=\"%s\">&#x2190; prev</a> " prev) "<span></span>")
              (format "<span>%d / %d</span>" current total)
              (if next (format " <a href=\"%s\">next &#x2192;</a>" next) "")
              "</nav>\n"))))

(defun gikoru--export-index (&optional posts-per-page)
  "Export paginated blog index to `gikoru-output-dir`."
  (make-directory gikoru-output-dir t)
  (let* ((ppp      (or posts-per-page gikoru-posts-per-page))
         (files    (directory-files gikoru-posts-dir t "\\.org$"))
         (all-meta (delq nil (mapcar #'gikoru--extract-post-meta files)))
         (sorted   (sort all-meta (lambda (a b)
                                    (string> (plist-get a :time)
                                             (plist-get b :time)))))
         (total    (length sorted))
         (pages    (max 1 (ceiling (/ (float total) ppp)))))
    (dotimes (i pages)
      (let* ((page-num (1+ i))
             (slice    (cl-subseq sorted (* i ppp) (min total (+ (* i ppp) ppp))))
             (org-name (if (= page-num 1) "index-tmp.org"
                         (format "pg%d-tmp.org" page-num)))
             (html-name (if (= page-num 1) "index.html"
                           (format "pg%d.html" page-num)))
             (org-path  (expand-file-name org-name  gikoru-output-dir))
             (html-path (expand-file-name html-name gikoru-output-dir))
             (body
              (concat
               (format gikoru-index-title-style gikoru-index-title page-num pages)
               "\n\n"
               (mapconcat
                (lambda (post)
                  (format gikoru-list-style
                          (gikoru--time-to-date (plist-get post :time))
                          (format "%s/posts/%s.html"
                                  gikoru-site-root (file-name-base (plist-get post :file)))
                          (plist-get post :title)))
                slice "\n")
               "\n#+BEGIN_EXPORT html\n"
               (gikoru--render-pagination page-num pages "pg")
               "#+END_EXPORT\n"))
             (merged (gikoru--merge-org-content
                      body (if (= page-num 1) "Index"
                             (format "Index (%d)" page-num)))))
        (with-temp-file org-path (insert merged))
        (with-current-buffer (find-file-noselect org-path)
          (org-html-export-to-html nil nil nil t)
          (rename-file (concat (file-name-sans-extension org-path) ".html")
                       html-path t)
          (kill-buffer))
        (delete-file org-path)))
    (message "  index  %d posts across %d page(s)" total pages)))

;;; ── Static assets ───────────────────────────────────────────────────────────

(defun gikoru--export-static ()
  "Copy static/blog/ assets to out/blog/."
  (when (file-directory-p gikoru-static-dir)
    (dolist (src (directory-files-recursively gikoru-static-dir ".*"))
      (let* ((rel  (file-relative-name src gikoru-static-dir))
             (dest (expand-file-name rel gikoru-output-dir)))
        (cond
         ((file-directory-p src) (make-directory dest t))
         ((string-suffix-p ".org" src t)
          (with-current-buffer (find-file-noselect src)
            (org-html-export-to-html nil nil nil t)
            (rename-file (concat (file-name-sans-extension src) ".html")
                         (concat (file-name-sans-extension dest) ".html") t)
            (kill-buffer)))
         (t (make-directory (file-name-directory dest) t)
            (copy-file src dest t)))))))

;;; ── Archive ─────────────────────────────────────────────────────────────────

(defun gikoru--month-name (month-num)
  (nth (1- (string-to-number month-num))
       '("January" "February" "March" "April" "May" "June"
         "July" "August" "September" "October" "November" "December")))

(defun gikoru--export-archive ()
  "Export archive page (grouped by year then month) to out/blog/archive/."
  (make-directory gikoru-output-archive-dir t)
  (let* ((files      (directory-files gikoru-posts-dir t "\\.org$"))
         (all-meta   (delq nil (mapcar #'gikoru--extract-post-meta files)))
         (public     (cl-remove-if-not (lambda (m) (plist-get m :public)) all-meta))
         (by-ym      (make-hash-table :test 'equal))
         (by-year    (make-hash-table :test 'equal)))

    ;; Group
    (dolist (m public)
      (let* ((t-str (plist-get m :time))
             (year  (substring t-str 0 4))
             (ym    (substring t-str 0 7)))
        (puthash ym   (cons m (gethash ym   by-ym   '())) by-ym)
        (unless (member m (gethash year by-year '()))
          (puthash year (cons m (gethash year by-year '())) by-year))))

    (let* ((years    (sort (hash-table-keys by-year) #'string>))
           (ym-keys  (sort (hash-table-keys by-ym)   #'string>))

           ;; TOC: one line per year with post count
           (toc-items
            (mapconcat
             (lambda (y)
               (let ((cnt (length (hash-table-values-for-year y by-ym ym-keys))))
                 (format "<li><a href=\"#y%s\">%s</a> <small>(%d post%s)</small></li>"
                         y y cnt (if (= cnt 1) "" "s"))))
             years "\n"))

           ;; Sections: year → months → posts
           (sections
            (mapconcat
             (lambda (year)
               (let* ((yms-for-year (seq-filter
                                     (lambda (ym) (string-prefix-p year ym))
                                     ym-keys))
                      (months-html
                       (mapconcat
                        (lambda (ym)
                          (let* ((mm    (substring ym 5 7))
                                 (mname (gikoru--month-name mm))
                                 (posts (sort (gethash ym by-ym '())
                                              (lambda (a b)
                                                (string> (plist-get a :time)
                                                         (plist-get b :time)))))
                                 (items (mapconcat
                                         (lambda (p)
                                           (let ((day  (substring (plist-get p :time) 8 10))
                                                 (link (format "%s/posts/%s.html"
                                                               gikoru-site-root
                                                               (file-name-base (plist-get p :file))))
                                                 (ttl  (plist-get p :title)))
                                             (format "<li><time datetime=\"%s\">%s</time> — <a href=\"%s\">%s</a></li>"
                                                     (substring (plist-get p :time) 0 10)
                                                     day link ttl)))
                                         posts "\n")))
                            (format "<section class=\"archive-month\">\n<h3>%s</h3>\n<ul class=\"archive-posts\">\n%s\n</ul>\n</section>"
                                    (format "%s %s" mname year) items)))
                        yms-for-year "\n")))
                 (format "<section class=\"archive-year\" id=\"y%s\">\n<h2>%s</h2>\n%s\n</section>"
                         year year months-html)))
             years "\n\n"))

           (body   (format
                    "#+BEGIN_EXPORT html\n<div class=\"archive\">\n<p class=\"archive-toc-title\">&gt; <strong><u>Archive</u></strong></p>\n<ul class=\"archive-toc\">\n%s\n</ul>\n<hr>\n%s\n</div>\n#+END_EXPORT\n"
                    toc-items sections))
           (merged (gikoru--merge-org-content body "Archive"))
           (tmp    (expand-file-name "archive-tmp.org"  gikoru-output-archive-dir))
           (out    (expand-file-name "index.html" gikoru-output-archive-dir)))

      (with-temp-file tmp (insert merged))
      (with-current-buffer (find-file-noselect tmp)
        (org-html-export-to-html nil nil nil t)
        (rename-file (concat (file-name-sans-extension tmp) ".html") out t)
        (kill-buffer))
      (delete-file tmp)
      (message "  archive  %d posts" (length public)))))

(defun hash-table-values-for-year (year ht ym-keys)
  "Count posts across all year-month keys belonging to YEAR."
  (apply #'append
         (mapcar (lambda (ym) (gethash ym ht '()))
                 (seq-filter (lambda (ym) (string-prefix-p year ym)) ym-keys))))

;;; ── Tags ────────────────────────────────────────────────────────────────────

(defun gikoru--export-tags ()
  "Export per-tag index pages and a master tags index."
  (make-directory gikoru-output-tags-dir t)
  (let* ((files    (directory-files gikoru-posts-dir t "\\.org$"))
         (all-meta (delq nil (mapcar #'gikoru--extract-post-meta files)))
         (tag-map  (make-hash-table :test 'equal)))

    ;; Build tag → [post ...] map
    (dolist (m all-meta)
      (dolist (tag (plist-get m :tags))
        (puthash tag (cons m (gethash tag tag-map '())) tag-map)))

    ;; Per-tag pages
    (maphash
     (lambda (tag posts)
       (let* ((slug    (gikoru--sanitize-tag tag))
              (tag-dir (expand-file-name slug gikoru-output-tags-dir)))
         (make-directory tag-dir t)
         (let* ((sorted (sort posts (lambda (a b)
                                      (string> (plist-get a :time)
                                               (plist-get b :time)))))
                (items  (mapconcat
                         (lambda (p)
                           (format gikoru-list-style
                                   (gikoru--time-to-date (plist-get p :time))
                                   (format "%s/posts/%s.html"
                                           gikoru-site-root
                                           (file-name-base (plist-get p :file)))
                                   (plist-get p :title)))
                         sorted "\n"))
                (header (format "#+BEGIN_EXPORT html\n<p>> <strong><u>#%s</u></strong></p>\n#+END_EXPORT\n" tag))
                (body   (concat header "\n" items))
                (merged (gikoru--merge-org-content body (format "#%s" tag)))
                (tmp    (expand-file-name "tag-tmp.org"  tag-dir))
                (out    (expand-file-name "index.html"   tag-dir)))
           (with-temp-file tmp (insert merged))
           (with-current-buffer (find-file-noselect tmp)
             (org-html-export-to-html nil nil nil t)
             (rename-file (concat (file-name-sans-extension tmp) ".html") out t)
             (kill-buffer))
           (delete-file tmp))))
     tag-map)

    ;; Master tags index
    (let* ((sorted-tags (sort (hash-table-keys tag-map) #'string<))
           (items (mapconcat
                   (lambda (tag)
                     (let ((cnt (length (gethash tag tag-map))))
                       (format gikoru-tag-list-style
                               (gikoru--sanitize-tag tag) tag cnt
                               (if (= cnt 1) "" "s"))))
                   sorted-tags "\n"))
           (body   (concat "#+BEGIN_EXPORT html\n<p>> <strong><u>Tags</u></strong></p>\n#+END_EXPORT\n\n" items))
           (merged (gikoru--merge-org-content body "Tags"))
           (tmp    (expand-file-name "tags-tmp.org"  gikoru-output-tags-dir))
           (out    (expand-file-name "index.html"    gikoru-output-tags-dir)))
      (with-temp-file tmp (insert merged))
      (with-current-buffer (find-file-noselect tmp)
        (org-html-export-to-html nil nil nil t)
        (rename-file (concat (file-name-sans-extension tmp) ".html") out t)
        (kill-buffer))
      (delete-file tmp))
    (message "  tags  %d tags" (hash-table-count tag-map))))

;;; ── pg/ (top-level blog pages) ──────────────────────────────────────────────

(defun gikoru--export-pg ()
  "Export .org files in pg/ as top-level blog pages."
  (when (file-directory-p gikoru-pg-dir)
    (dolist (orgfile (directory-files gikoru-pg-dir t "\\.org$"))
      (let* ((title  (with-temp-buffer
                       (insert-file-contents orgfile)
                       (goto-char (point-min))
                       (if (re-search-forward "^#\\+TITLE:[ \t]*\\(.*\\)$" nil t)
                           (string-trim (match-string 1))
                         (file-name-base orgfile))))
             (body   (gikoru--read-file orgfile))
             (merged (gikoru--merge-org-content body title))
             (tmp    (expand-file-name (concat (file-name-base orgfile) "-tmp.org")
                                       gikoru-output-dir))
             (out    (expand-file-name (concat (file-name-base orgfile) ".html")
                                       gikoru-output-dir)))
        (with-temp-file tmp (insert merged))
        (with-current-buffer (find-file-noselect tmp)
          (org-html-export-to-html nil nil nil t)
          (rename-file (concat (file-name-sans-extension tmp) ".html") out t)
          (kill-buffer))
        (delete-file tmp)
        (message "  pg  %s" (file-name-base orgfile))))))

;;; ── Atom feed ───────────────────────────────────────────────────────────────

(defun gikoru--xml-escape (s)
  (xml-escape-string s))

(defun gikoru--read-org-body (file)
  "Read FILE and return body text (skipping the first 4 metadata lines)."
  (with-temp-buffer
    (insert-file-contents file)
    (goto-char (point-min))
    (forward-line 4)
    (string-trim
     (replace-regexp-in-string
      "^#\\+BEGIN_EXPORT.*\n\\|^#\\+END_EXPORT.*\n" ""
      (buffer-substring-no-properties (point) (point-max))))))

(defun gikoru--generate-atom-feed (input-dir output-file feed-meta)
  (let ((entries '()))
    (dolist (file (directory-files input-dir t "\\.org$"))
      (let ((meta (gikoru--extract-post-meta file)))
        (when meta
          (let* ((title   (plist-get meta :title))
                 (time    (plist-get meta :time))
                 (link    (format "%s/posts/%s.html"
                                  gikoru-atom-alt
                                  (file-name-base file)))
                 (id      (format "%s/posts/%s"
                                  (string-trim-right gikoru-atom-id "/")
                                  (file-name-base file)))
                 (content (if (plist-get meta :protected)
                              "<p>[protected post]</p>"
                            (let ((body (gikoru--read-org-body file)))
                              (with-temp-buffer
                                (insert body)
                                (org-export-as 'html nil nil t))))))
            (push (list :title title :time time :link link :id id :content content)
                  entries)))))
    (setq entries (sort entries (lambda (a b) (string> (plist-get a :time) (plist-get b :time)))))
    (with-temp-file output-file
      (insert "<?xml version=\"1.0\" encoding=\"utf-8\"?>\n")
      (insert (format "<feed xmlns=\"http://www.w3.org/2005/Atom\">\n"))
      (insert (format "  <title>%s</title>\n" (gikoru--xml-escape (plist-get feed-meta :title))))
      (insert (format "  <id>%s</id>\n" (plist-get feed-meta :id)))
      (insert (format "  <updated>%s</updated>\n" (plist-get feed-meta :updated)))
      (insert (format "  <author><name>%s</name><uri>%s</uri></author>\n"
                      (gikoru--xml-escape (plist-get feed-meta :author))
                      (plist-get feed-meta :author_uri)))
      (dolist (lnk (plist-get feed-meta :links))
        (insert (format "  <link rel=\"%s\" href=\"%s\"%s/>\n"
                        (plist-get lnk :rel) (plist-get lnk :href)
                        (if (plist-get lnk :type)
                            (format " type=\"%s\"" (plist-get lnk :type)) ""))))
      (dolist (e entries)
        (insert "  <entry>\n")
        (insert (format "    <title>%s</title>\n" (gikoru--xml-escape (plist-get e :title))))
        (insert (format "    <link href=\"%s\"/>\n" (plist-get e :link)))
        (insert (format "    <id>%s</id>\n" (plist-get e :id)))
        (insert (format "    <updated>%s</updated>\n" (plist-get e :time)))
        (insert (format "    <content type=\"html\"><![CDATA[%s]]></content>\n"
                        (plist-get e :content)))
        (insert "  </entry>\n"))
      (insert "</feed>\n"))
    (message "  atom  %d entries" (length entries))))

;;; ── Entry point ─────────────────────────────────────────────────────────────

(defun gikoru ()
  "Build the entire blog: posts, index, static, archive, pg, atom feed, tags."
  (interactive)
  (gikoru--export-posts)
  (gikoru--export-index gikoru-posts-per-page)
  (gikoru--export-static)
  (gikoru--export-archive)
  (gikoru--export-pg)
  (gikoru--generate-atom-feed
   gikoru-posts-dir gikoru-atom-feed-file
   (list :title      gikoru-atom-title
         :author     gikoru-atom-author
         :author_uri gikoru-atom-author-uri
         :id         gikoru-atom-id
         :updated    (format-time-string "%Y-%m-%dT%H:%M:%S%:z" nil t)
         :links      (list (list :rel "alternate" :href gikoru-atom-alt)
                           (list :rel "self" :href gikoru-atom-self
                                 :type "application/atom+xml"))))
  (gikoru--export-tags)
  (message "gikoru done."))

(provide 'gikoru)
;;; gikoru.el ends here
