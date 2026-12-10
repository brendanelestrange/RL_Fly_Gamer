# Guide

## Downloads

| What | Where | Notes |
|---|---|---|
| uv (recommended) | [docs.astral.sh/uv](https://docs.astral.sh/uv/getting-started/installation/) | installs Python 3.12 for you, so you can skip the next row |
| Python 3.10+ | [python.org/downloads](https://www.python.org/downloads/) | only if not using uv |
| Julia 1.9+ | [julialang.org/downloads](https://julialang.org/downloads/) | optional: `juliacall` downloads Julia if none is found |
| FlyWire connectome | [codex.flywire.ai/api/download](https://codex.flywire.ai/api/download?dataset=fafb) | free Google sign-in. Dataset FAFB v783, Princeton synapse table. Save as `connections_princeton.csv` in this folder (unzip if `.gz`). Columns: `pre_root_id,post_root_id,neuropil,syn_count,nt_type` |
| Neuron positions (optional) | same page | for the real brain shape in the viewer. Save as `coordinates_princeton.csv`. Columns: `root_id,position,supervoxel_id` |
| Python packages | [numpy](https://pypi.org/project/numpy/), [gymnasium](https://pypi.org/project/gymnasium/), [flappy-bird-gymnasium](https://pypi.org/project/flappy-bird-gymnasium/), [pygame](https://pypi.org/project/pygame/), [juliacall](https://pypi.org/project/juliacall/) | installed by the command below |

## Setup (once)

With [uv](https://docs.astral.sh/uv/getting-started/installation/) (recommended, `brew install uv`):

```bash
uv venv --python 3.12 && source .venv/bin/activate
uv pip install numpy "gymnasium[classic-control,toy-text,box2d]" flappy-bird-gymnasium pygame juliacall
```

Without uv: replace the first line with `python3 -m venv .venv && source .venv/bin/activate` and
`uv pip` with `pip`. A uv-made `.venv` has no `pip` inside, so always use `uv pip` there.

If `box2d` fails to install, install `swig` (`uv pip install swig`) and try again. The first run takes
about a minute to build a cache. Always `source .venv/bin/activate` first.

## Commands

| Command | Does |
|---|---|
| `python fly_gym.py list` | list the 9 games |
| `python fly_gym.py random cartpole` | score of random play (baseline) |
| `python fly_gym.py test --load players/cartpole.npz` | score a trained player over 100 games (`--render` to watch) |
| `python fly_gym.py train cartpole --save cartpole.npz` | train a new player (about 10 min for CartPole) |
| `python fly_viewer.py` | watch the trained players in the browser |
| `python fly_viewer.py --game cartpole --learn` | watch an untrained brain learn |

Games: `cartpole`, `acrobot`, `mountaincar`, `lunarlander`, `pendulum`, `frozenlake`, `cliffwalking`,
`blackjack`, `flappy`, or any gymnasium id.

## Useful flags

| Flag | For | Meaning |
|---|---|---|
| `--episodes N` | test, random | games to play (default 100) |
| `--steps N` | train | how long to train |
| `--seed N` | train | different wiring and games |
| `--learner stdp` | train | change synapses instead of training a readout (weaker) |
| `--no-brain` | train | control: same learner without the brain |
| `--neuropils A,B` | train | brain regions to simulate |
| `--gap N` | flappy | pipe gap in pixels |
| `--port N` | viewer | default 8303 |

`python fly_gym.py train --help` lists the rest.

## Docker server (auto-updating)

Run the viewer in Docker so it updates itself from `main`: see [docker/README.md](docker/README.md).

## Viewer page

Pick a player, pause (Space), step one decision (→), new game, speed, Flappy gap. Click a legend entry
to show one group of neurons.

## Errors

| Message | Fix |
|---|---|
| `No module named 'gymnasium'` | activate `.venv` |
| `player file not found` | players are in `players/` |
| `no game called ...` | see `fly_gym.py list` |
| "schematic layout" | `coordinates_princeton.csv` missing (still works) |
