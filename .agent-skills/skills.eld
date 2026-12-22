;; The skill repositories to clone and pull: each a name (its folder in
;; .agent-skills/), then its properties.
((mattpocock
  :url "https://github.com/mattpocock/skills"
  :branch "main"                                     ; optional: else the default branch
  :prefix "matt-"                                    ; optional: else the name and -, in the / menu
  :exclude ("in-progress/" "misc/" "deprecated/")))  ; optional: folders not to load
