(dolist (name '("reader" "core" "calc" "one" "two" "state" "live" "arguments" "interpreter"
                "classes" "methods" "combination" "objects"
                "conditions" "restarts" "session" "debugger"
                "bytecode" "machine" "compiler" "vm-session"
                "heap" "collectors" "words" "conversion" "flat" "heap-vm"
                "cps" "tree-cps" "cek" "winders" "effects" "task-library"
                "syntax" "rules" "expansion" "places" "phases" "image" "bootstrap"))
  (load (merge-pathnames (format nil "src/~A.lisp" name) *load-truename*)))
