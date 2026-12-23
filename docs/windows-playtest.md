# Temple Life Sim Windows playtest

Extract the entire ZIP and run `TempleLifeSim.exe` with `TempleLifeSim.pck` beside it. Check `BUILD.txt` for the source commit.

## Living Temple playtest

Start a fresh Season for the new behavior. Saves use input replay, so an old save may diverge. Back it up before using a new build.

**Fastest test** — run Play_Talk_To.bat. The two staged scenes use a temporary Season. The theft and witness are set up deliberately. All responses and later decisions use the game systems.

1. Play the thief. The witness opens the talk. Try the quick answers for returning the item, paying for silence, asking for mercy or saying the owner allowed it. Leave and right-click the owner's bed chest to choose **Slip the item back**.
2. Play the witness. Give the thief time to return it. At the deadline right-click the owner's bed and choose **Check the promised return**. An empty chest restores your original report. Other witnesses keep their own reports.
3. In a fresh attempt, say the owner gave permission. A sceptical witness may refuse at once. A trusting one can ask the owner and confront you later.
4. In a regular Season, practise side by side for five minutes. Keep an eye out for your partner during free time. Memories can lead to conversations for three days. Try the same after a spill. A dirty robe travels through the laundry system, and a neighbor can remember a kind word or a slight.
5. If you owe a disciple a favor, a dusty room can give them a reason to come collect. On acceptance, get a broom and clean a dirty patch in the agreed room before the deadline. Unfinished work restores the debt.
6. If the hall closes after cooking, check the kitchen shelf for unissued servings. A carried or plated tray is already out of the kitchen. Smoke or fire can block the shelf too.
7. Aim at the last working leg of a pouncing beast. Check the attack confirmation for the consequence. Disable the limb and verify the move disappears. A crippled limb remains attached. Severed geometry is currently supported for Shell of Many Blades’ legs, eyes and tail.

## Talk To

[talk-to.md](talk-to.md) explains how a line is built.

- [ ] Open Talk To on somebody. Choose **Find out**, then **Ask**, then a topic. Change the tone and check that the preview changes. Nothing happens until **Say it**. The transcript should match the preview.
- [ ] Ask somebody to carry a dinner invitation: **Get action**, **Request**, **Carry a message to somebody**. The messenger should walk over and deliver it. They come back with the answer.
- [ ] Join two ideas with **+ Another idea**, such as a piece of news and a request. The reply should deal with both.
- [ ] Tell somebody a false story about another disciple. Only the untrue part of the preview is marked **[LIE]**, with the reason below it. The person hearing it sees no mark. They may believe it, doubt it or ask how you know.
- [ ] When somebody says what they like, ask about it, say you like it too, or say you do not. Tell somebody about your own favourite thing with **Bond**, **Small talk**. Ask twice about something they love, and they may thank you for it later.
- [ ] Say that you are happy. It should never be marked as a lie.
- [ ] Choose **Play**, then **Riddle**, then **Make up my own…**. Pick an answer and clues. Clues with a ✓ fit the answer, and the others are for nonsense. See what they guess.
- [ ] Tell a story you made up. Add up to three embellishments. Press **Surprise me** a few times. Somebody who liked it may tell it to others later.
- [ ] Promise to clean a room, then skip it. The other person should remember.
- [ ] Refuse to answer an accusation. Say something unrelated and watch how it is taken.
- [ ] With another disciple in earshot, whisper to an adjacent partner. Repeat something different loudly. Only the loud line should be remembered by the bystander.
- [ ] Watch two disciples talk without you. Their answers should make sense.

## Swords and animation

- [ ] Start as an ordinary disciple. Inspect the weapon rack or the Woodshed tool chest. Take a scabbard, then a sword. Check that the scabbard sits across the back and the sword appears in the inventory.
- [ ] Right-click your disciple to **Draw your sword**, then **Sheathe your sword**. The blade moves between hand and scabbard. Drop the scabbard with the sword inside, pick it up again, and confirm the gear and sprite agree. An unequipped disciple should have no cosmetic sword.
- [ ] Spar with a disciple who is training. Watch an unarmed exchange and a fight with a drawn sword. Check that the body and robe stay visible through the swing, guard, and return to idle. Try viewing from both sides and confirm a custom sword keeps its shape and colors.
- [ ] Try a Training Yard stance and an ordinary action such as dusting, gardening, eating, or meditation. Check that the action plays, the sprite stays visible, and walking resumes normally. A downed disciple should still switch to their downed appearance.

## Portraits, lectures, and escorts

- [ ] Create a disciple with distinctive hair, robes, or facial hair. Compare their map sprite with the inspect portrait. Check another disciple and compare expressions when someone is happy, hurt, or asleep.
- [ ] Start a Season as an Elder. At lecture time in the Buddha Hall, choose **Compose a lecture**. Pick what listeners should gain first, then the opening image, main idea, and closing words. Change one fragment and verify the preview changes. Deliver a skill or morale lecture and check the listener result.
- [ ] Attend the Elders’ meeting and right-click your Elder to open the escort agenda. Assign two disciples, choose a travel approach, and check the notice board for the departure and return report. Review the report at a later meeting.
- [ ] To test a played escort, take control of one of the named disciples before muster. Right-click your disciple for the Mountain Gate action. When both members arrive, try fast-forwarding the trip and pausing it. If your disciple returns, control should resume at the gate with the game paused.
- [ ] In a longer Season, watch for injuries, illness, a village attachment, or a beast that follows a survivor home. Check that the consequence persists after the return report.

## Quick regressions

- [ ] Check that the Elder’s rota, yard drills, morning bell coverage, and meeting still work.
- [ ] In a Small Season, find the Medicine Hall, use a garden tool, and watch the physician prepare remedies. Serve a table from a kitchen tray.
- [ ] Drag an awake character and check struggle, the call for help, and witness reactions with and without a wet rag. Place a downed character on a Medicine Hall cot and check that treatment is queued.
- [ ] Set the clock to **4×**, pause, and issue **Walk here**. Walking should resume at **4×**. Save and reload a Season with an escort underway if you have one.

If something fails, include the source commit in `BUILD.txt`, the Season seed, your role, the action and location, and whether you were using a new or loaded Season.

## Repeatable chest encounter

Use `Play_Talk_To.bat` beside the Windows game or at the root of the source checkout with a Godot 4.8 editor executable. Pick 1 to steal, 2 to witness a theft, or 3 for the normal game. In the editor, run `scenes/talk_playtest.tscn` directly for the thief role. For the exported executable, the launcher passes user arguments (`-- talk_thief` or `-- talk_witness`) to the title scene rather than trying to override the exported startup scene. In the editor, the direct scene route `godot res://scenes/talk_playtest.tscn -- witness` still works.

The two scenarios use seed 4242 and disable Season persistence. They stage a friendly relationship, place both disciples by an actual chest, and guarantee notice for one theft. The conversation uses the regular incident, inventory, report and relationship systems. Leaving without a deal preserves the witness's decision. Returning a keepsake does not guarantee silence. An accusation that has already reached an Elder cannot be undone by buying the witness's silence.

### Negotiating an incident

- [ ] As the thief, ask what silence would cost. Asking should not pay a coin or remove the report. If the first offer is refused, try another.
- [ ] Offer to dust the witness's room for silence. Leave without saying it and check that no deal exists. Then say it, dust a dirty patch there before the deadline and check that the deal holds. Repeat and miss the deadline: that witness may report you after all. Other witnesses decide for themselves.

## Robes and storage

- Open your chest at your bed. Change into a spare or padded robe, or undress to the permanent base layer. The sleeves stay with the robe. Keepsakes have a separate waist pouch.
- A personal chest has 16 spaces shared by spare robes, their contents, gear and valuables. Store an item from your active hand, then retrieve it. A chest stays anchored at the bed.
- Empty a dirty robe into the chest to make it available for laundry duty. To wash it yourself, take the emptied robe, right-click the well, wash for eight minutes and return it to the chest. A rotating outer disciple also collects laundry.
- Use the optional `--movement` flag with `tools/watch_season.gd` for a per-minute record of location, activity and goals.


## First post-playtest implementation pass

- Ask an unwell disciple how they feel, offer to notify the physician. Find the actual physician; the care promise should remain pending until you tell them in person. The physician's examination and treatment report, not the promise, records what happens.
- In a temple fire, observe a witness raising the alarm, nearby people moving clear, and a responder actually obtaining a bucket, filling it at the well and dousing reachable flames. No bucket or a blocked route must not produce a douse.
- Compare breakfast after minor versus severe refectory damage. A lightly scorched but usable hall can serve normally. An unsafe hall explicitly cancels normal service and only offers emergency rations if the kitchen shelf is safe. When a batch is ready, check the shelf for remaining cooked portions.
- Sever an eye or limb, let the same beast flee, then return to combat. Its severed target should remain unavailable. In a diorama live battle, actual combatants should be hidden from the overworld view rather than duplicated; unrelated disciples remain visible. Visual loss of individual procedural body parts and GPU camera quality still need a graphical playtest.
