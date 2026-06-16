;;; emacs-kokoro.el --- Read buffer/region aloud via kokoro-onnx -*- lexical-binding: t; -*-

;; A thin Emacs front-end over the repo's `say-kokoro' script.
;; Speak the region (or whole buffer), or save it to a wav file.

;;; Usage:
;;   (require 'emacs-kokoro)        ;; after adding this dir to load-path
;;   (setq emacs-kokoro-python "~/.venv/global/bin/python3")  ;; venv w/ kokoro-onnx
;;   (setq emacs-kokoro-script  "~/Documents/codes/emacs-kokoro-onnx/say-kokoro")
;;   C-c r  -> speak     C-c w -> save wav     C-c v -> pick voice

;;; Code:

(defgroup emacs-kokoro nil "Kokoro TTS for Emacs." :group 'multimedia)

(defcustom emacs-kokoro-python nil
  "Python interpreter that has kokoro-onnx + soundfile installed.
When nil, `emacs-kokoro--python' auto-detects one: it tries the
interpreters in `emacs-kokoro-python-candidates' (first that can
`import kokoro_onnx'), falling back to plain \='python3\=' on PATH.
Set this explicitly to override auto-detection."
  :type '(choice (const :tag "Auto-detect" nil) (string :tag "Path"))
  :group 'emacs-kokoro)

(defcustom emacs-kokoro-python-candidates
  '("python3" "python"
    "~/.venv/global/bin/python3"
    "~/.venv/kokoro/bin/python3")
  "Python interpreters to probe when `emacs-kokoro-python' is nil.
Probed in order; the first that can import kokoro_onnx wins.
\='python3\=' first means a venv active in Emacs's environment is preferred."
  :type '(repeat string) :group 'emacs-kokoro)

(defvar emacs-kokoro--python-cache nil
  "Cached result of `emacs-kokoro--python'.")

(defun emacs-kokoro--has-kokoro-p (py)
  "Return non-nil if interpreter PY can import kokoro_onnx."
  (let ((bin (executable-find (expand-file-name py))))
    (and bin
         (eq 0 (call-process bin nil nil nil
                             "-c" "import kokoro_onnx")))))

(defun emacs-kokoro--python ()
  "Resolve the python interpreter to use.
Honour `emacs-kokoro-python' if set, else auto-detect and cache."
  (cond
   (emacs-kokoro-python (expand-file-name emacs-kokoro-python))
   (emacs-kokoro--python-cache emacs-kokoro--python-cache)
   (t (setq emacs-kokoro--python-cache
            (or (seq-find #'emacs-kokoro--has-kokoro-p
                          emacs-kokoro-python-candidates)
                ;; nothing has the module; fall back to a python on PATH
                (or (executable-find "python3") "python3"))))))

(defun emacs-kokoro-reset-python ()
  "Forget the auto-detected interpreter (re-detect on next use)."
  (interactive)
  (setq emacs-kokoro--python-cache nil)
  (message "kokoro python: %s" (emacs-kokoro--python)))

(defcustom emacs-kokoro-script
  (expand-file-name "say-kokoro"
                    (file-name-directory (or load-file-name buffer-file-name "")))
  "Path to the say-kokoro script."
  :type 'string :group 'emacs-kokoro)

(defcustom emacs-kokoro-voice "af_heart"
  "Voice name (see `emacs-kokoro-pick-voice')."
  :type 'string :group 'emacs-kokoro)

(defcustom emacs-kokoro-speed 1.0
  "Speech speed multiplier."
  :type 'number :group 'emacs-kokoro)

(defcustom emacs-kokoro-lang "en-us"
  "Language code."
  :type 'string :group 'emacs-kokoro)

(defvar emacs-kokoro--proc nil "Current TTS process.")

(defun emacs-kokoro--text ()
  "Region if active, else whole buffer."
  (if (use-region-p)
      (buffer-substring-no-properties (region-beginning) (region-end))
    (buffer-string)))

(defun emacs-kokoro--args (&optional save)
  (append (list (expand-file-name emacs-kokoro-script)
                "--voice" emacs-kokoro-voice
                "--speed" (number-to-string emacs-kokoro-speed)
                "--lang" emacs-kokoro-lang)
          (when save (list "--save" (expand-file-name save)))))

(defun emacs-kokoro--run (text args msg &optional sentinel)
  (emacs-kokoro-stop)
  (setq emacs-kokoro--proc
        (make-process
         :name "emacs-kokoro"
         :command (cons (emacs-kokoro--python) args)
         :connection-type 'pipe
         :noquery t
         :buffer (get-buffer-create "*emacs-kokoro*")
         :sentinel (or sentinel #'ignore)))
  (process-send-string emacs-kokoro--proc text)
  (process-send-eof emacs-kokoro--proc)
  (message "%s" msg))

;;;###autoload
(defun emacs-kokoro-read ()
  "Speak the region (or whole buffer) aloud."
  (interactive)
  (emacs-kokoro--run (emacs-kokoro--text) (emacs-kokoro--args) "Speaking…"))

;;;###autoload
(defun emacs-kokoro-save (file)
  "Save the region (or whole buffer) as a wav FILE."
  (interactive (list (read-file-name "Save wav to: " nil "out.wav")))
  (emacs-kokoro--run
   (emacs-kokoro--text) (emacs-kokoro--args file) "Generating wav…"
   (lambda (_p e) (when (string-match-p "finished" e)
                    (message "Saved %s" file)))))

;;;###autoload
(defun emacs-kokoro-stop ()
  "Stop current playback/generation."
  (interactive)
  (when (process-live-p emacs-kokoro--proc)
    (delete-process emacs-kokoro--proc))
  (setq emacs-kokoro--proc nil))

;;;###autoload
(defun emacs-kokoro-pick-voice ()
  "Choose a voice via completion."
  (interactive)
  (let* ((out (with-temp-buffer
                (call-process (emacs-kokoro--python) nil t nil
                              (expand-file-name emacs-kokoro-script) "--list-voices")
                (split-string (buffer-string) "\n" t)))
         (v (completing-read (format "Voice (now %s): " emacs-kokoro-voice) out nil t)))
    (setq emacs-kokoro-voice v)
    (message "Voice set to %s" v)))

;;;###autoload
(defun emacs-kokoro-set-speed (n)
  "Set speech speed to N."
  (interactive (list (read-number "Speed: " emacs-kokoro-speed)))
  (setq emacs-kokoro-speed n)
  (message "Speed set to %s" n))

(defvar emacs-kokoro-map
  (let ((m (make-sparse-keymap)))
    (define-key m (kbd "C-c r") #'emacs-kokoro-read)
    (define-key m (kbd "C-c w") #'emacs-kokoro-save)
    (define-key m (kbd "C-c R") #'emacs-kokoro-stop)
    (define-key m (kbd "C-c v") #'emacs-kokoro-pick-voice)
    m)
  "Suggested keymap; not bound by default.")

(provide 'emacs-kokoro)
;;; emacs-kokoro.el ends here
