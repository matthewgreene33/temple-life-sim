# Talk To

One system carries every conversation in the temple: the player's, and the ones disciples have with each other. This guide covers how a line works and how to add to it. The design it follows is "Talk To modular communication design".

## A line

A line is meaning first. The words are written from the meaning.

```
{ "ideas": [ {"i": "request", "act": {"a": "coin", "n": 1}, "reason": "friend"} ],
  "tone": 0,        # polite, warm, blunt
  "volume": 1,      # whisper, normal, loud
  "all": false }    # true when said to everybody in the group
```

- A line holds up to three ideas, joined with *and, but, because, if* or *else*.
- An idea has an intent (`i`), and one value for each part that intent needs.
- `re` says which earlier idea it answers. Leave it out for something new.
- Game code reads the meaning. It never reads the words.

Saying a line takes one temple minute. The answer comes a minute later, so other people have time to walk over.

## The files

| File | What it holds |
|---|---|
| `data/talk/intents.json` | The 59 intents in 12 groups: the parts each needs, which quick answers fit, how it lands |
| `data/talk/pieces.json` | What can go in a part: feelings, reasons, harms, deadlines and so on |
| `data/talk/replies.json` | Quick answers, with the traits and feelings that make a disciple pick each one |
| `data/talk/words.json` | Phrasings for each intent |
| `data/talk/small_talk.json` | Subjects, real events, and the pieces a thought is made of: qualities, habits, memories, wishes, reasons, "what if" situations, nicknames |
| `data/talk/play.json` | Parts for made-up riddles and stories, and the embellishments |
| `scripts/social/conversation.gd` | Sessions, turns, who joins, who overhears. `say()` is the only way anything is said |
| `scripts/talk/pieces.gd` | What this speaker may put in each part. Player and disciples are checked against the same list |
| `scripts/talk/facts.gd` | Claims: what people know, how they know it, whether it is true |
| `scripts/talk/words.gd` | Meaning to words |
| `scripts/talk/hearing.gd` | What a line does to the listener: believe, feel, remember |
| `scripts/talk/answers.gd` | How a disciple answers |
| `scripts/talk/openers.gd` | Why a disciple starts talking |
| `scripts/talk/deeds.gd` | What a yes turns into: coins, tasks, meetings, promises |
| `scripts/talk/provenance.gd` | How somebody came to know a thing: who told whom, whether anybody in the chain saw it, how sure they are, whether it was a secret or was checked |
| `scripts/talk/ventures.gd` | Plans two people carry out together: the appointment, each one's part, and what comes of it |
| `scripts/talk/errands.gd` | Messages carried by somebody else, and agreed dinners |
| `scripts/talk/small_talk.gd` | Subjects, thoughts and questions: which pieces fit together, and their words |
| `scripts/talk/outcome.gd` | What came of a talk, written in the feed when it ends: how feelings moved and why, what was learned, how they stand now. It only watches and is not saved |
| `scripts/talk/opinions.gd` | What each person thinks of anything, who told them, and how talk changes it. Also shared jokes, nicknames and "what would you do" |
| `scripts/talk/news.gd` | What really happened, who saw it, and who has been told |
| `scripts/talk/afterwards.gd` | What people go and do because of talk: look at the place, visit a room, warn a friend, confront somebody |
| `scripts/talk/play.gd` | Riddles, stories and embellishments people make up: guessing, judging, retelling, "Surprise me" |
| `scripts/ui/conversation_panel.gd` | The window |
| `scripts/ui/people_panel.gd` | The people you know (M, or "What I know" during a talk): find somebody by name, see what you know and who told you |

## A thought

Small talk is a subject and a thought about it, and both are built from pieces:

```
{"i": "chat", "subject": "frogs", "think": {"k": "did", "v": "chased", "place": "roof"}}   # I was chased by frogs on the roof.
{"i": "ask", "topic": {"on": "idea", "what": "frogs", "ask": "does", "with": "fear"}}         # What do frogs fear?
```

A subject is a topic or object (`"frogs"`), a person (`{"who": 3}`), something of somebody's (`{"own": "mother", "who": 3}`), a room (`{"place": "kitchen"}`) or a real event (`{"event": 4}`).

`opinions.lean()` says how far a person agrees with any thought, from their traits, their feelings about the subject and what they were talked into. An answer, an argument and a change of mind all come from that number. `heard` holds what each person was told and by whom, so people can quote each other, notice a changed story and spot a false quote.

An event starts when the game calls `news.happened()`. The people nearby saw it, and others learn of it by being told. After a day everybody has heard. Where somebody was is a fact, and saying otherwise is a lie. Whose fault it was is an opinion.

What happened, who did it and who saw it are facts as well: the `tell`, `who` and `witness` thoughts. `news.fact()` says whether one is so *as far as that person knows*. Somebody who was told the wrong winner repeats it in good faith, until a witness corrects them. Asked about something they missed, people name a witness or say they only heard. In the window, "Talk about something that happened" is a shorter way to the same `chat` and `ask` lines.

Once a talk is about an event, later lines call it "it". The log keeps the full name.

## A plan

"Plan something together" is an ordinary line with a plan, a time and who does what. The rows are `plans` in `pieces.json`, and `do` says how each is carried out in `ventures.gd`.

A yes makes an appointment at the well. When both come, each has a part to do in the world. A theft needs an empty room, and the lookout stops most passers-by from seeing. Two people who go to somebody first tell each other what they know, and it stays hearsay. Watching somebody only leads to an Elder if one of them sees something, unless the leader is the lying sort. If one stays away, the other resents it. Somebody who only pretended to agree tells an Elder and warns the one it was aimed at.

The player does their own part by hand, and it counts when it really happens. What to do next is in the favours line at the top.

## Rules to keep

- **No whole lines in the data.** A remark or a question that exists only as a finished sentence cannot be built by the player, so it does not belong. Shortcuts fill in the same drop-downs.

- **Saying is not doing.** Asking for a coin moves no coin. Only `deeds.commit()` carries out a yes.
- **Everybody uses the same pieces.** A disciple cannot say something the player could not build by hand, and a quick answer is an ordinary line.
- **Lies are built like truths.** The preview colours only the untrue part of the player's line and says why. The listener gets no mark and has to judge it.
- **The player decides what they feel.** Sharing a feeling is never a lie unless the player chooses not to mean it.
- **Anything mentioned can be picked up.** `small_talk.subject_of()` finds the subject of a line. A new kind of small statement needs a subject there.
- **A talk counts as a whole.** When both enjoyed it and each said at least two things, it brings them closer than any single line. The third good one in a day adds little.
- **Some things wait.** From 9:30 p.m. to the first bell people only ask why you are awake, or open up to a friend. Nobody declares love where others can hear, or again within four days of a no.
- **The player decides what they like,** and their disciple then likes it. Saying the opposite later gets noticed.
- **A tall tale is not a lie.** Made-up stories and embellishments get their own mark, and nobody holds them against the teller as a lie.
- **Nothing tells the speaker whether it worked.** They find out from what people do and say.
- **Nobody knows what they did not see or hear.** A claim carries its source, and passing it on adds "so-and-so told me".
- **Nobody becomes a witness by hearing.** Only the person who saw a thing says "I saw it". A report, an accusation and a judgment all read the same record in `provenance.gd`.
- **The hidden truth stays hidden.** Whether a claim is true is shown only while watching with All-seeing on.
- **A question gets an answer.** Either what they know, a plain refusal, or "I do not know", and the reply names the subject.
- **People hiding nearby are not shown** in the list of who is around.
- **Courting is for adults only.** `pieces.grown()` checks both people.
- **Passing judgment needs authority.** An authority who believes a false accusation can punish an innocent person.

## How it meets the minds

`hearing.gd` weighs a line by the listener's traits, their feelings about the speaker, and what they already know. Praise before a favour can sour. Whether they say so or keep it to themselves depends on the person. Strong lines, such as an insult or a kind word on a bad day, become memories in the mind system. Beliefs from talk are ordinary rumours there, so they spread and can be acted on.

`answers.gd` finds what is still open (a question, a request, an accusation), picks a stance from traits and relationship, then fills it with something the disciple really knows or a lie made from it. Leaving an accusation unanswered looks like admitting it.

## Saves

Saves replay the player's input. Each spoken line is stored in the journal, and talk rolls its own dice. When adding a random choice, use `conversations.rng`. Do not depend on dictionary order.

## Adding to it

- **A new subject:** add a row to `subjects` in `small_talk.json`, and list the pieces that suit it. Every other piece still works with it.
- **A new piece of small talk:** add a row to `is`, `does`, `did`, `want` or `cause`. It then works with every subject.
- **A new kind of event:** add a row to `events`, and call `conversations.news.happened()` where it happens. `say` holds what happened, what it looked like (after "looked like") and what came after. `key` is for events somebody wins or does. A moment the Season records with `add_moment()` only needs a line in `SEASON` in `news.gd`; `{text}` stands for the Season's own sentence.

- **A new phrasing:** add it to `words.json`, under `lines` for an intent, or under `also` for a small fixed phrase. `*` stands for the part that changes. The phrase unsaid for the longest is picked, so more rows mean fewer repeats.
- **Plain menus, funny sentences:** a `label` is what a menu shows. It says in ordinary English what the choice does. The broken-translation voice belongs in `words`, `said` and `words.json`, which are what people say. Menus and the log write claims with `words.plain_clause()`, not `clause()`. Each intent has a `hint`, one line on what it does.
- **A new piece:** add a row to the right list in `pieces.json`.
- **A new plan:** add a row to `plans`. Give it `do`, `bad` if the Elders would mind, and `you` and `me` if the two have different parts. A new `do` needs a plan and an ending in `ventures.gd`.
- **A new quick answer:** add it to `replies.json`, then name it in an intent's `replies`.
- **A new thing people can ask for:** add the act in `deeds.gd` and its words in `words.gd`, and offer it in `pieces.gd`.

Then run the talk tests:

```
godot --headless --path . -s res://tests/run_tests.gd -- --filter=test_talk
```
