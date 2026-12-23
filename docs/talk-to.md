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
| `data/talk/intents.json` | The 57 intents in 12 groups: the parts each needs, which quick answers fit, how it lands |
| `data/talk/pieces.json` | What can go in a part: feelings, reasons, harms, deadlines and so on |
| `data/talk/replies.json` | Quick answers, with the traits and feelings that make a disciple pick each one |
| `data/talk/words.json` | Phrasings for each intent |
| `data/talk/small_talk.json` | 57 subjects from frogs to bad sleep: good and bad things to say, questions and answers |
| `data/talk/play.json` | Parts for made-up riddles and stories, and the embellishments |
| `scripts/social/conversation.gd` | Sessions, turns, who joins, who overhears. `say()` is the only way anything is said |
| `scripts/talk/pieces.gd` | What this speaker may put in each part. Player and disciples are checked against the same list |
| `scripts/talk/facts.gd` | Claims: what people know, how they know it, whether it is true |
| `scripts/talk/words.gd` | Meaning to words |
| `scripts/talk/hearing.gd` | What a line does to the listener: believe, feel, remember |
| `scripts/talk/answers.gd` | How a disciple answers |
| `scripts/talk/openers.gd` | Why a disciple starts talking |
| `scripts/talk/deeds.gd` | What a yes turns into: coins, tasks, meetings, promises |
| `scripts/talk/errands.gd` | Messages carried by somebody else, and agreed dinners |
| `scripts/talk/small_talk.gd` | What an idea is about, what can be said back, who asked about what, and how talk changes tastes |
| `scripts/talk/play.gd` | Riddles, stories and embellishments people make up: guessing, judging, retelling, "Surprise me" |
| `scripts/ui/conversation_panel.gd` | The window |

## Rules to keep

- **Saying is not doing.** Asking for a coin moves no coin. Only `deeds.commit()` carries out a yes.
- **Everybody uses the same pieces.** A disciple cannot say something the player could not build by hand, and a quick answer is an ordinary line.
- **Lies are built like truths.** The preview colours only the untrue part of the player's line and says why. The listener gets no mark and has to judge it.
- **The player decides what they feel.** Sharing a feeling is never a lie unless the player chooses not to mean it.
- **Anything mentioned can be picked up.** `small_talk.subject_of()` finds the subject of a line. A new kind of small statement needs a subject there.
- **The player decides what they like,** and their disciple then likes it. Saying the opposite later gets noticed.
- **A tall tale is not a lie.** Made-up stories and embellishments get their own mark, and nobody holds them against the teller as a lie.
- **Nothing tells the speaker whether it worked.** They find out from what people do and say.
- **Nobody knows what they did not see or hear.** A claim carries its source, and passing it on adds "so-and-so told me".
- **People hiding nearby are not shown** in the list of who is around.
- **Courting is for adults only.** `pieces.grown()` checks both people.
- **Passing judgment needs authority.** An authority who believes a false accusation can punish an innocent person.

## How it meets the minds

`hearing.gd` weighs a line by the listener's traits, their feelings about the speaker, and what they already know. Praise before a favour can sour. Whether they say so or keep it to themselves depends on the person. Strong lines, such as an insult or a kind word on a bad day, become memories in the mind system. Beliefs from talk are ordinary rumours there, so they spread and can be acted on.

`answers.gd` finds what is still open (a question, a request, an accusation), picks a stance from traits and relationship, then fills it with something the disciple really knows or a lie made from it. Leaving an accusation unanswered looks like admitting it.

## Saves

Saves replay the player's input. Each spoken line is stored in the journal, and talk rolls its own dice. When adding a random choice, use `conversations.rng`. Do not depend on dictionary order.

## Adding to it

- **A new phrasing:** add it to `words.json`, under `lines` for an intent, or under `also` for a small fixed phrase. `*` stands for the part that changes. The phrase unsaid for the longest is picked, so more rows mean fewer repeats.
- **A new piece:** add a row to the right list in `pieces.json`.
- **A new quick answer:** add it to `replies.json`, then name it in an intent's `replies`.
- **A new thing people can ask for:** add the act in `deeds.gd` and its words in `words.gd`, and offer it in `pieces.gd`.

Then run the talk tests:

```
godot --headless --path . -s res://tests/run_tests.gd -- --filter=test_talk
```
