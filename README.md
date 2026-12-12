# AAA — a tiny neural-net AI for the Z80

**Plain English for CP/M 2.2. It runs entirely on the Z80, with no outside help.**

> **BETA — looking for testers.**
> AAA has only been tested in an emulator throttled to a real 4 MHz.
> It has **not yet been run on real hardware**. If you have a Z80 machine running CP/M,
> please try it and open an issue with what happened.

```
A>aaa copy my text files to b then what's on b
  A:LETTER.TXT   -> B:LETTER.TXT   done
  A:NOTES.TXT    -> B:NOTES.TXT    done
  2 files copied.
  3 files on B:
  LETTER.TXT    NOTES.TXT     STORY.TXT

A>aaa delete the backups
  A:DIARY.BAK     A:LETTER.BAK
  Erase 2 files? (Y/N) n
  OK, nothing changed.

A>aaa how fast are you
  4 MHz. About a thousand times slower than your phone.

A>aaa tell me a joke
  There are 10 kinds of people: those who know binary and those who don't.
```

## What it does

- **Understands what you mean, not exact commands.** It handles typos and sentences it has never seen
  (`dur`, `lsit b`, `show me what is on the second drive`, `get rid of all the backups`).
- **Files:** list, find (on every drive), show, copy, rename, erase, move, run `.COM` and `.BAS` programs.
- **Several jobs in one line:** `run stat then list b`, `copy the poem to b and show it`.
- **Remembers "it" and "them":** `find the poem` then `copy it to b`.
- **Asks when unsure.** If it isn't confident, it asks `Did you mean: ...?`
  Erasing and moving **always** ask Y/N first.
- **Small talk** on 54 topics: greetings, how are you, jokes, riddles, dice, coin flip,
  "who are you", "what is a Z80", and more. Answers are written in advance; the net picks the topic.

## How to use

| You type | What happens |
|---|---|
| `A>AAA <sentence>` | does one job, then back to `A>` |
| `A>AAA` | conversation mode (`>>` prompt); type `BYE` to leave |
| `HELP` | examples |
| `#<sentence>` | debug: shows the chosen class and all scores |

Anything typed **without** `AAA` goes to CP/M as usual.

## Requirements

| | |
|---|---|
| CPU | Z80 (it uses Z80-only instructions, so an 8080 will not work) |
| OS | CP/M 2.2 (CP/M 3 should work but is untested) |
| Free TPA | about **51 KB** (39 KB program + 8 KB copy buffer + work space) |
| Terminal | anything; `CLS` sends VT100 `ESC[2J ESC[H` |
| Programs | `.BAS` files need `MBASIC.COM` on the current drive or `A:` (not included) |

## How it works

```
sentence ──► letter trigrams + whole words ──► hash into 1024 buckets
         ──► 64 hidden units  (2-bit weights: -3 -1 +1 +3, no multiply)
         ──► 66 outputs       (8-bit weights)
         ──► 12 commands + 54 chat topics
```

- **The net decides *what* to do; hand-written rules decide *which files*.**
  Rules handle wildcards, drives, `TO`/`FROM`, "it", and words like "letters" → `*.TXT`.
- **Trained on 156,000 generated sentences** with deliberate typos and 20% of the input
  randomly hidden, using quantization-aware training so the 2-bit weights are exact.
- **The Z80 gives bit-identical scores** to the Python integer model (checked on 139 sentences).
- **It scores 131 / 134 (97.8%)** on hand-written sentences that are not in the training data.
- **Speed:** about 0.1 s per sentence at 4 MHz.

| Part | Bytes |
|---|---|
| Layer 1 weights (1024 × 64 × 2 bits) | 16,384 |
| Layer 2 weights (64 × 66 × 8 bits) | 4,224 |
| Hash tables + biases | 582 |
| Chat answers | 7,554 |
| Code + messages | 8,769 |
| Word list + class names | 2,041 |
| **AAA.COM** | **39,554** |

## Files

```
AAA.COM            ready to run
src/aaa.asm        Z80 source (sjasmplus)
src/model.inc      trained weights (generated)
src/words.inc      word list (generated)
train/train.py     sentence generator + training + export   (Python 3, PyTorch)
train/chat_data.py chat topics: example phrases and answers
train/gen_words.py builds words.inc
```

### Build

```
cd src
sjasmplus aaa.asm            -> AAA.COM
```

### Retrain

```
cd train
python train.py              -> ../src/model.inc
python gen_words.py          -> ../src/words.inc
```

## Beta testers: please report

1. Your machine and CP/M version
2. Did it start? Did file jobs work?
3. How long does one sentence take?
4. Any sentence it misunderstood (copy it exactly)
