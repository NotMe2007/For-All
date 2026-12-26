# ZenX Chess Engine

A small, strong chess engine in one Luau file. It runs offline inside Roblox or with the plain `luau` program: no HTTP, no native code, no other files.

- **Written from scratch.** The code, the tables and the net are our own, none of them is copied from another engine.
- **Its judgement is a small neural net of our own** (768 inputs, 2 x 48, 8 outputs by number of pieces). The net first learned from this engine's own searches. In the last round [Stockfish](https://stockfishchess.org) 19 was the teacher: it gave the scores for 11 million positions from our own games. Nothing of Stockfish itself is in this folder.
- **Everything is here:** the readable source, the net, the trainer and the tests.

## Files

| File | What it is |
|---|---|
| `engine.lua` | the ready engine with the net inside. This is the file to use |
| `engine.src.lua` | the readable source. Edit this one |
| `net.bin` | the trained net (16 bit numbers) |
| `pack.py` | `engine.src.lua` + `net.bin` -> `engine.lua` |
| `example.lua` | small example |
| `test.py`, `suite.txt` | move rules, speed and 137 test positions |
| `trainer/` | the same engine in Rust, for making practice games fast, training nets and playing matches |

## Use

`engine.lua` is a chunk that returns the engine:

```lua
local E = loadstring(source)()      -- source = the text of engine.lua
E.position(nil, { "e2e4", "e7e5" }) -- nil = the normal start, or a FEN; then the moves played
local r = E.search({ time = 1 })    -- seconds
print(r.uci, r.score, r.depth)      -- best move, score in centipawns for the side to move, depth
```

`E.search` options: `time`, `soft` (start no new depth after this many seconds), `depth`, `nodes`, `exclude`, `cancelled()`, `yield(t)` (wait a frame here so that the game does not freeze), `onDepth(result)`.
Also there: `E.moves()`, `E.legal(uci)`, `E.play(uci)`, `E.eval()`, `E.idle()` (the moves that are neither a pawn move nor a capture), `E.scores(o)`, `E.perft(d)`, `E.clear()`.

## Test

`test.py` needs the [Luau](https://github.com/luau-lang/luau/releases) program on your PATH (or its path in the variable `LUAU`).

```
python test.py perft
python test.py bench 7
python test.py suite
```

`bench 7` and `trainer bench ../net.bin 7` must give the same number of positions: the Luau engine and the Rust one play exactly the same moves.

## How it is trained

1. **Play.** The engine plays games against itself. Every quiet position is stored with the score its own search gave and with the result of the game.
2. **Teacher (last round only).** `rescore` lets a Stockfish program on your PC score the stored positions again (1000 positions searched for each). You have to download Stockfish yourself.
3. **Train.** A net learns to give those scores at a glance (plain Adam on the CPU).
4. **Match.** The new net plays thousands of games against the old one, every opening with both colours. Only a net that wins is kept.
5. **Repeat** with the better net.

The first games used a very simple hand-written evaluation (material and a few square bonuses). In the later rounds, 60 of 100 games start from common opening lines or from a position out of one of our lost games. Those moves only set the starting position, the scores came from our own searches up to round 5.

```
cd trainer
cargo build --release
mkdir data
target/release/trainer gen ../net.bin "" 8 1000000 800 1 data/a
target/release/trainer train new.bin 10 8 10 ../net.bin data/a_*.bin
target/release/trainer match new.bin "" ../net.bin "" 8 500 8000 8000 1
cd ..
python pack.py trainer/new.bin
```

- `gen <net> <settings> <threads> <positions> <positions searched per move> <seed> <output>`. Use `-` as the net to start from nothing.
- `rescore <stockfish program> <threads> <positions searched each> <scale, we used 0.85> <0 = all> <output folder> <files>`
- `train <new net> <rounds over the data> <threads> <weight of the game result in %> <start net or -> <files>`
- `match <net A> <settings A> <net B> <settings B> <threads> <pairs of games> <positions A> <positions B> <seed>`

What the rounds gave in our own matches (Elo against the net before it):

| Round | Gain |
|---|---|
| 1 (against the hand-written evaluation) | +253 |
| 2 | +219 |
| 3 | +86 |
| 4 | +63 |
| 5 | +18 |
| 6 (Stockfish as the teacher) | +140 |

Things that did not work: a high weight on the game result (35%) made every net weaker. With our own scores 10% was best, with Stockfish's scores 0%.

## License

MIT, see `LICENSE`. You may use it anywhere, also in closed scripts, as long as the license text stays with it. Stockfish is not part of this folder and has its own license (GPL v3).
