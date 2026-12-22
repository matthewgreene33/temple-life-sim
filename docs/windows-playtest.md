# Temple Life Sim Windows playtest

Extract the entire ZIP and run `TempleLifeSim.exe` with `TempleLifeSim.pck` beside it. Check `BUILD.txt` for the source commit.

## Living Temple playtest

Start a fresh Season for the new behavior. Saves use input replay, so an old save may diverge. Back it up before using a new build.

**Fastest test** — run Play_Talk_To.bat. The two staged scenes use a temporary Season. The theft and witness are set up deliberately. All responses and later decisions use the game systems.

1. Play the thief. Choose the one-hour return offer, select a tone and volume and review the deadline. Cancel and try again. If accepted, leave and right-click the owner’s bed chest. Choose **Slip the item back**. A witness has to reach the chest after the deadline to see what is there.
2. Play the witness. Give the thief an hour. At the deadline right-click the owner’s bed and choose **Check the promised return**. An empty chest restores your original report. An interrupted inspection expires after three more hours without inventing a verdict. Other witnesses retain their reports.
3. In a fresh attempt, claim permission. A skeptical witness may refuse immediately. A trusting one can approach the owner, compare accounts and confront you later. A genuine apology can soften a grudge. It leaves the report intact.
4. In a regular Season, practise side by side for five minutes. Keep an eye out for your partner during free time. Memories can lead to conversations for three days. Try the same after a spill. A dirty robe travels through the laundry system, and a neighbor can remember a kind word or a slight.
5. If you owe a disciple a favor, a dusty room can give them a reason to come collect. On acceptance, get a broom and clean a dirty patch in the agreed room before the deadline. Unfinished work restores the debt.
6. If the hall closes after cooking, check the kitchen shelf for unissued servings. A carried or plated tray is already out of the kitchen. Smoke or fire can block the shelf too.
7. Aim at the last working leg of a pouncing beast. Check the attack confirmation for the consequence. Disable the limb and verify the move disappears. A crippled limb remains attached. Severed geometry is currently supported for Shell of Many Blades’ legs, eyes and tail.

## Talk To

- [ ] Choose **Ask a question → How they’re feeling → Friendly → Normal**. Go back and change the tone. Check that the wording changes and the other disciple waits for **Say it**. Confirm once and compare your transcript with the preview.
- [ ] Build a favor involving another disciple. Use **Start over** at the preview. Check that no coin changed hands and no task started. Repeat with a meeting and check that no appointment appeared.
- [ ] With another disciple in earshot, whisper to an adjacent partner. Repeat a different line loudly. Check which line the bystander remembers.
- [ ] After personally witnessing an offense, approach the offender. Check that **Accuse them** offers the right incident. A secondhand account alone should never unlock that accusation.
- [ ] Review a bluff or deliberate lie. Check the warning on the choice, the preview, and the transcript. Check that the warning stays out of the words other disciples hear.
- [ ] Ask for a practice partner and meet in the training yard. Compare both disciples’ relations before practice and after five minutes together. A missed appointment should give no practice bonus.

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

- [ ] As the thief, explain what you did and ask what silence would cost. Neither line should pay a coin or remove the report. If your first offer is refused, try a different one.
- [ ] Offer to dust the witness’s assigned room. Cancel at the preview and check that no deal exists. Accept the deal and dust a dirty patch in that room before the stated deadline. Repeat and miss the deadline: the original witness may resume their report. Other witnesses and evidence remain independent.

## Robes and storage

- Open your chest at your bed. Change into a spare or padded robe, or undress to the permanent base layer. The sleeves stay with the robe. Keepsakes have a separate waist pouch.
- A personal chest has 16 spaces shared by spare robes, their contents, gear and valuables. Store an item from your active hand, then retrieve it. A chest stays anchored at the bed.
- Empty a dirty robe into the chest to make it available for laundry duty. To wash it yourself, take the emptied robe, right-click the well, wash for eight minutes and return it to the chest. A rotating outer disciple also collects laundry.
- Use the optional `--movement` flag with `tools/watch_season.gd` for a per-minute record of location, activity and goals.


## First post-playtest implementation pass

- Use the one-screen composer: select a subject, tone and volume, then change an earlier dropdown. The exact preview should update. Only **Say it** speaks; **Start over** cancels. Favor invitations should display the exact completion deadline.
- Ask an unwell disciple how they feel, offer to notify the physician, and cancel once at the preview. Accept and find the actual physician; the care promise should remain pending until you tell them in person. The physician's examination and treatment report, not the promise, records what happens.
- In a temple fire, observe a witness raising the alarm, nearby people moving clear, and a responder actually obtaining a bucket, filling it at the well and dousing reachable flames. No bucket or a blocked route must not produce a douse.
- Compare breakfast after minor versus severe refectory damage. A lightly scorched but usable hall can serve normally. An unsafe hall explicitly cancels normal service and only offers emergency rations if the kitchen shelf is safe. When a batch is ready, check the shelf for remaining cooked portions.
- Sever an eye or limb, let the same beast flee, then return to combat. Its severed target should remain unavailable. In a diorama live battle, actual combatants should be hidden from the overworld view rather than duplicated; unrelated disciples remain visible. Visual loss of individual procedural body parts and GPU camera quality still need a graphical playtest.
