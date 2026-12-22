;; The skill repositories to clone and pull: each a name (its folder in
;; .agent-skills/, and its skills' prefix in the / menu), then its properties.
((mattpocock
  :url "https://github.com/mattpocock/skills"
  :branch "main"                                     ; optional: else the default branch
  :exclude ("in-progress/" "misc/" "deprecated/")))  ; optional: folders not to load
