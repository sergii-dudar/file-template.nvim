# The demo of the README. Render it with `demo/render.sh` (it builds the project and sets DEMO_PROJECT).
#
# The tape drives the Neovim of this machine with its real config. It uses these keys:
#   <leader>e   show the current file in Neo-tree        a      Neo-tree: add a file
#   <C-h>       go to the window on the left             <C-e>  LuaSnip: next choice
Output demo.gif

Set Shell "bash"
Set FontFamily "CaskaydiaCove Nerd Font"
Set FontSize 36
Set Width 2560
Set Height 1440
Set Padding 0
Set TypingSpeed 40ms
Set Framerate 30

Hide
Type "cd $DEMO_PROJECT && clear && nvim -i NONE src/main/java/com/acme/order/Order.java" Enter
Sleep 6s
Show

# 1. a new file from Neo-tree: show the current file in the tree, go to the tree, add a file
Sleep 1s
Space
Type "e"
Sleep 1200ms
Ctrl+H
Sleep 700ms
Type "a" Sleep 700ms
Type "OrderService.java" Sleep 500ms Enter
Sleep 1200ms
Enter
Sleep 3s

# 2. one more from Neo-tree: the exception template, with its choice
Escape
Ctrl+H
Sleep 700ms
Type "a" Sleep 700ms
Type "OrderNotFoundException.java" Sleep 500ms Enter
Sleep 1200ms
Enter
Sleep 2s
Ctrl+E
Sleep 1200ms
Ctrl+E
Sleep 1200ms

# 3. a new file with :e
Escape
Type ":e src/test/java/com/acme/order/OrderServiceTest.java" Sleep 500ms Enter
Sleep 2s
Type "createsAnOrder"
Sleep 2500ms

Hide
Escape
Type ":qa!" Enter
Sleep 500ms
