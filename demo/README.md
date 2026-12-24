# Combat demo

A small stand-alone duel to judge one question: is a clear "read the blow, answer it" loop fun?
It is **not** part of the game and changes nothing in it. It has none of the contextual kung fu layer.

- Your opponent closes in and freezes just before contact. You answer, and both play as one motion.
- Duck beats the high claw, sidestep beats the spinning kick, hop beats the sweep.
- A right dodge gives a free strike: hit the head, or break the limb he attacked with.
- A broken arm removes the high claw and guard. A broken leg removes the sweep and hop.
- Breath pays for guards and feints. Both sides' breath is on screen, so you know when a feint is possible.

Keys 1-5 or the mouse.

Left out on purpose, and still in the design: elevation aiming, weapons, techniques, more than two fighters.

## Run or export

    demo/build.sh /tmp/demo          # a tiny project of its own; imports in about a minute
    godot --path /tmp/demo
