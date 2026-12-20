;;; $DOOMDIR/config/telegram/crew.el -*- lexical-binding: t; -*-
;; Your agents on Telegram, this config's side (config/telegram.el, YOUR
;; AGENTS ON TELEGRAM). Loaded from config/telegram.el.
;;
;; Agent workspace Telegram tells a linked crew's agent how to answer a
;; message from Telegram (`agent-workspace-telegram-agent-context'): short,
;; for a phone. This config's agents are told where that rule is written:
;; the writing style's section Replies read in Telegram
;; (skills/writing-style/SKILL.md), each time the package tells them.

(declare-function agent-workspace-telegram-agent-context "agent-workspace-telegram-agent")

(defun +my/telegram-crew-style (agent)
  "Where AGENT's replies read in Telegram are written of, if it's told of
Telegram at all (its crew linked, the bot set up); else nil. In
`agent-workspace-context-functions', after the package's."
  (when (and (fboundp 'agent-workspace-telegram-agent-context)
             (agent-workspace-telegram-agent-context agent))
    "Your replies read in Telegram follow the writing style's section Replies read in Telegram."))

(add-hook 'agent-workspace-context-functions #'+my/telegram-crew-style 90)
