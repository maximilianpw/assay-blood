# assay

assay proves that a build works on a real stage, and remembers how far it got.

Tests on your machine don't show that a deployment works: that the database is created, that the hosts answer, that
the app can sign in with the password it was given. To know that, you deploy to a throwaway stage, look, and remove it
again. Such a run takes long, breaks halfway for reasons that have nothing to do with the app, and leaves things
behind that cost money.

You write that run down as a list of shell commands. assay goes through it and

- goes on where it stopped, after a failure, a Ctrl-C or a crash, without repeating what already passed;
- keeps "the app is wrong" apart from "the step itself broke" and "it isn't ready yet";
- won't let you prove a build again that was already refuted, until the build changes;
- hides credentials in everything it prints and stores;
- removes a stage once its build is proved, and leaves it up for you to look at when something failed;
- shows which stages are still up.

It knows nothing about any cloud. A step is a command, and its exit status says how it went.

```console
$ assay run demo
…
greeter demo: refuted

  ✓ start the worker             0.1s                started in /tmp/tmp.PaeSXQwpBg, with the password <password>
  ✓ it is ready                  1.1s, 2 attempts
  ✗ it greets people by name     0.2s                refuted: asked as Ada, got: Hello Ada!
  ✓ it refuses a wrong password  0.1s                asked as Eve, got: wrong password

Build        74f251abfd7d
Look at      /home/ada/.local/state/assay/greeter/demo/2026-12-24T23-33-46-250Z/logs/003-it-greets-people-by-name.log
Not covered  many requests at the same time
Still up     Go on: assay run demo --again --plan /home/ada/assay-blood/examples/greeter/assay.toml
             Remove it: assay down demo --plan /home/ada/assay-blood/examples/greeter/assay.toml
Record       /home/ada/.local/state/assay/greeter/demo/2026-12-24T23-33-46-250Z
```

## State of it

It is young. Its tests kill it, interrupt it and fill its pipes, but the stages in them are folders and small programs.
It hasn't been used on a real cloud account yet. Linux on x86-64 is the only system it is built and tested on.

It is written in [Blood](https://github.com/anomalyco/blood).

## Install

With [Nix](https://nixos.org):

```sh
nix run git+https://tangled.org/maximilian.pw/assay-blood -- --help
nix profile install git+https://tangled.org/maximilian.pw/assay-blood
```

Without Nix, install Blood 0.0.19 and build it:

```sh
git clone https://tangled.org/maximilian.pw/assay-blood
cd assay-blood
blood pkg fetch
blood build assay.main --release -o ./build/assay
export PATH="$PWD/build:$PATH"
```

It needs `$XDG_RUNTIME_DIR`, a folder in memory that only you can read, for the credentials of a stage. A desktop or
SSH login on a system with systemd sets it. Steps are run with `sh`.

## Try it

Clone this repository and go to [examples/greeter](examples/greeter). It is a tiny app whose stage is a folder and a
background program, so it needs no account anywhere. Its README leads you through a proof, a bug that is refuted, a fix,
and a run that you stop and continue.

## Use it for your app

Put an `assay.toml` next to your code:

```toml
app = "shop"
stages = ["preview-*"]                  # the only stages this plan may touch
not_covered = ["browser hydration"]     # printed in every report

# The last line it prints names the build being proved. It has to change whenever the deployed code does,
# so this one refuses while the folder app/ has changes that are in no commit.
subject = """
test -z "$(git status --porcelain -- app)" || { echo "app has uncommitted changes"; exit 1; }
git rev-parse HEAD
"""

[[step]]
do = "create the database"              # changes the stage
run = "./ops/create-db.sh"

[[step]]
check = "hosts answer"                  # asks the stage something
run = "./ops/hosts.sh"
wait = "10m"                            # how long "not yet" is accepted

[[down]]
do = "destroy everything"
run = "./ops/destroy.sh"

[[down]]
check = "nothing is left"
run = "./ops/list-leftovers.sh"
```

A check tells assay what it found by how it ends:

```sh
#!/bin/sh
# ops/hosts.sh
code=$(curl -s -o /dev/null -w '%{http_code}' "https://$ASSAY_STAGE.example.com/health") || code=none
echo "health answered $code"
case $code in
  200) exit 0 ;;                        # passed
  none | 502 | 503) exit $ASSAY_LATER ;; # not yet: ask again
  *) exit $ASSAY_REFUTED ;;             # the app is wrong
esac                                    # any other status: the step itself broke
```

Then run `assay run preview-1`. The name of the stage is yours to choose, as long as `stages` allows it.

[docs/plans.md](docs/plans.md) has every key of a plan, how steps hand on ids and credentials, and what is repeated
when. Read its part about [steps that can be cut off](docs/plans.md#steps-that-can-be-cut-off) before you let a step
create something that costs money.

## Commands

| Command | What it does |
|---|---|
| `assay run STAGE` | Goes on from the first step that hasn't passed. When all have, it removes the stage. |
| `assay run STAGE --keep` | Leaves a proved stage up. A later `run` without `--keep` removes it. |
| `assay run STAGE --again` | Accepts a build that was refuted, and repeats the checks that passed. For when the check was wrong, not the app. |
| `assay down STAGE` | Removes the stage and its credentials. |
| `assay status` | Lists every stage, and which ones are still up. |

`run` and `down` read `assay.toml` in the current folder, or the file named with `--plan`.

| Exit status | Meaning |
|---|---|
| 0 | proved, or taken down |
| 1 | refuted: the app is wrong |
| 2 | refused to start; the message says why |
| 3 | a step broke |
| 4 | something never got ready |
| 6 | not taken down: something may still be up |
| 128 + signal | interrupted, such as 130 after Ctrl-C |

## What it keeps

Records are in `~/.local/state/assay/<app>/<stage>/<time>/`, or under `$ASSAY_STATE` if that is set:

- `journal.jsonl`: every step that started and ended, written as it happens. assay continues from this.
- `logs/`: the output of each step, with credentials hidden.
- `report.txt`, and `down.txt` once a removal was tried. The first line of each says how it went.

Credentials are only in `$XDG_RUNTIME_DIR/assay/<app>/<stage>/secrets/`, which is in memory, and gone once the stage is
removed.

## Work on it

`nix develop` gives you Blood. Then:

```sh
blood pkg fetch                                      # once
blood test assay
blood build assay.main --release -o ./build/assay
sh crash_test.sh build/assay                         # kills it with SIGKILL in the middle of a step
sh example_test.sh build/assay                       # follows the README of the example
```

`nix flake check` does all of it in a sandbox, and is what CI runs.

| File in `assay/` | What it is about |
|---|---|
| `main.blood` | the command line, `assay status` |
| `plan.blood` | reading and checking `assay.toml` |
| `runner.blood` | the way through a plan: which step is next, when to stop, taking the stage down |
| `resume.blood` | which record a run goes on with, and which builds are refused |
| `step.blood` | one step: its attempts, its facts, and what its answer is worth |
| `attempt.blood` | one process: its session, output, time limit and end |
| `redactor.blood` | finding and hiding credentials |
| `journal.blood` | the record on disk, and mending one that was cut off |
| `places.blood`, `files.blood` | the folders, the lock on a stage, and writing files that a crash can't tear |
| `verdict.blood`, `report.blood` | what can come out, and how it is shown |

The tests are in files named after what they are about, such as `removing_tests.blood`.

The code lives on [Tangled](https://tangled.org/maximilian.pw/assay-blood), where issues and pull requests go.
[GitHub](https://github.com/maximilianpw/assay-blood) has a mirror.

## Licence

[MIT](LICENSE)
