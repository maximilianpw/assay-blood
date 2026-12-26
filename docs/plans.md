# Writing a plan

- [The plan](#the-plan)
- [A step](#a-step)
- [How a step ends](#how-a-step-ends)
- [Handing on ids: facts](#handing-on-ids-facts)
- [Handing on credentials: secrets](#handing-on-credentials-secrets)
- [Programs that keep running](#programs-that-keep-running)
- [What runs, and what is repeated](#what-runs-and-what-is-repeated)
- [Steps that can be cut off](#steps-that-can-be-cut-off)
- [Removing a stage](#removing-a-stage)
- [Without a login session](#without-a-login-session)

## The plan

| Key | Needed | Meaning |
|---|---|---|
| `app` | yes | A name in small letters, digits and dashes. Records are kept under it. |
| `stages` | yes | The stages this plan may touch. A `*` at the end stands for one or more small letters, digits and dashes; a stage name can't hold anything else. shakedown refuses every other stage, so leave production out. |
| `subject` | yes | A command. The last line it prints names the build being proved. |
| `root` | no | The folder that commands run in, seen from the plan. Default: the plan's own folder. |
| `not_covered` | no | A list of what this plan doesn't show. It is printed in every report. |
| `[[step]]` | yes | The steps, in order. |
| `[[down]]` | no | The steps that remove the stage. A plan without them is for a stage that stays. |

`subject` is what a verdict belongs to, so it has to change whenever the deployed code does. A commit id is only right
if you deploy what is committed. A hash of the built files, or the id your registry gave the image, is better. If the
command fails or takes longer than two minutes, `shakedown run` refuses to start, so build before you call it.
`shakedown down` works without it.

## A step

```toml
[[step]]
check = "hosts answer"
run = "./ops/hosts.sh"
wait = "10m"
every = "10s"
limit = "1m"
```

| Key | Default | Meaning |
|---|---|---|
| `do` or `check` | | Its name. `do` changes the stage, `check` only asks it something. Each name can be used once in a plan. |
| `run` | | The command, given to `sh -c`. |
| `wait` | none | How long "not yet" is accepted. |
| `every` | `5s` | The pause between two attempts. |
| `limit` | `20m` | How long one attempt may take. |

Times are written as `90s`, `30m` or `2h`.

A step gets these variables besides the ones shakedown was started with:

| Variable | Meaning |
|---|---|
| `SHAKEDOWN_STAGE` | the stage |
| `SHAKEDOWN_SUBJECT` | the build |
| `SHAKEDOWN_FACTS` | a file for ids that later steps need |
| `SHAKEDOWN_SECRETS` | a folder in memory for credentials |
| `SHAKEDOWN_REFUTED`, `SHAKEDOWN_LATER` | the two exit statuses described next |

It has no terminal and no input, so a command that asks a question fails instead of waiting for ever.

## How a step ends

| Exit status | Meaning |
|---|---|
| 0 | It passed. |
| `$SHAKEDOWN_REFUTED` | The app is wrong. |
| `$SHAKEDOWN_LATER` | Not yet. It is asked again until `wait` is over, each time in a new process. |
| anything else | The step itself broke. That says nothing about the app. |

The last line it prints is the reason shown in the report, so end a check with what it saw: `asked /health, got 500`.

Only use `$SHAKEDOWN_REFUTED` for an answer from the app that is wrong. A missing tool, an expired login or a network
that is down must not count against the build. With `set -e`, everything you didn't think of ends as "broke", which is
right.

## Handing on ids: facts

```sh
id=$(create-database "shop-$SHAKEDOWN_STAGE")
echo "DATABASE_ID=$id" >> "$SHAKEDOWN_FACTS"
```

Every later step finds `$DATABASE_ID` in its environment, also in a later run. Facts are kept in the record on disk, so
no credential belongs there; shakedown refuses a line that holds one it knows. Names are made of `A-Z`, `0-9` and `_`.
They can't start with `SHAKEDOWN_` or replace a variable that was already there when shakedown started.

## Handing on credentials: secrets

```sh
create-password > "$SHAKEDOWN_SECRETS/db-password"
```

Later steps read the file. Every value of six characters or more in this folder is hidden in all output, also when it is
percent-encoded or escaped, but not in other encodings such as base64. The name of its file stands there instead: the
content of a file called `db-password` is shown as `<db-password>`.

- In a JSON file, every text counts as a value. In any other file it is every line, what follows its first `=` or `:`,
  what stands between quotes, and the password in a URL. Give a value from another kind of file, such as `.netrc`, a
  file of its own as well.
- Write a value to the folder before you print it. `create-password | tee "$SHAKEDOWN_SECRETS/db-password"` does both at
  once. shakedown holds every line back for a moment because of that, but on a very busy machine the moment can be too
  short.
- Put only credentials there. Any other word in it disappears from the output too, and can't be a fact.
- What looks like a credential, such as `token=…`, a cookie or the password in a URL, is hidden as `<secret>` or similar
  even if it isn't in the folder, and can't be a fact.
- A value that you replace or delete stays hidden only until shakedown ends. Keep an old credential in a file of its own
  while something may still print it.
- The folder is empty after a reboot, and usually after you log out. Steps that passed aren't repeated to fill it again.
  If a later step needs it, remove the stage and start again. A `[[down]]` step shouldn't depend on it alone. On a
  server, `loginctl enable-linger` keeps the folder when you log out.

## Programs that keep running

What a step leaves running is stopped when the step ends. A program that has to stay, such as a local server, needs a
session of its own and its own output:

```sh
setsid --wait sh -c './server > server.log 2>&1 &'
```

The `--wait` matters. After `setsid ./server &`, the step can end before `setsid` has taken effect, and the server is
then stopped with it, now and then.

## What runs, and what is repeated

- While a stage is up, a step that passed isn't run again, even if its script changed. To repeat the checks, use
  `--again`; to repeat everything, remove the stage. Once a stage was removed, `shakedown run` starts from the
  beginning.
- A `do` runs only when everything before it passed.
- After a refuted check, the other checks still run, up to the next `do`. After a `do` that failed, or something that
  never got ready, nothing more is asked, because the answers would wrongly count against the app. So put a check as
  early as it can be answered.
- A refuted build is refused on every stage until it changes, or until the check passes with `--again`.
- `--again` leaves out the checks before the first `do`. What they ask, such as "nothing exists yet", is only true once.
- A new build may go on a stage where the last one still is. All steps run again, and get the facts of the last build.
  Until the first `do`, a refuted check then only counts as broken, because it may have asked the old build. So a check
  of what the new build does belongs behind the step that deploys it.
- Only one shakedown works on a stage at a time.

## Steps that can be cut off

Ctrl-C, a crash or a power cut can hit a `do` when it has done half its work. It then runs again from its start. So

- it has to accept what it already did: look for the database before creating it, or remove the old one first;
- it should write the id of what it creates to `$SHAKEDOWN_FACTS` at once, not at its end. After Ctrl-C or a crash of
  shakedown, `[[down]]` finds the thing by it;
- it should build names from `$SHAKEDOWN_STAGE`, so that things can be found without any record. After a power cut that
  is the only way, because the facts of a step that hasn't ended are only in memory.

On Ctrl-C, every process of the step gets one SIGTERM, and SIGKILL five seconds later. A second Ctrl-C skips the wait.
If shakedown itself was killed and its step still runs, the next `shakedown run` refuses to start beside it and names
it.

## Removing a stage

When everything passed, the `[[down]]` steps run, unless you gave `--keep`. When something failed, the stage stays up so
that you can look at it, and the report shows the command that removes it.

- All `[[down]]` steps run, even if one fails.
- They have to accept that there is nothing to remove, or that a fact is missing because its `do` broke too early. Write
  `${DATABASE_ID:-}`, and look for the thing by its name as well.
- End with a check that nothing is left. If it finds something, the next `shakedown down` runs all of them again.
- A removal that failed or was cut off has to be finished with `shakedown down` before the stage can be used again.
- A stage is removed by the plan it was started with. Another plan whose `[[down]]` differs is refused until that is
  done. If the first plan has no `[[down]]`, add the steps there.
- Plans with the same `[[down]]` count as the same plan, also in another copy of the repository. If a stage is made of
  local files, remove it from the folder it was started in.
- `shakedown down` on a stage without any record runs the `[[down]]` steps too, in case something is there.

`shakedown status` shows what is still up. A stage where no `do` has run yet is `not up`, and one without `[[down]]`
`stays`:

```console
$ shakedown status
greeter demo                         removed   proved, build 00def75d6a4f, opened 2026-12-24T23:33:48.160Z
greeter try-1                        STILL UP  stopped, build 00def75d6a4f, opened 2026-12-24T23:41:12.004Z
```

## Without a login session

In a container, in CI or in a system service there may be no `$XDG_RUNTIME_DIR`. Give shakedown a folder in memory that
only you can read:

```sh
export XDG_RUNTIME_DIR=$(mktemp -d -p /dev/shm)
```

Use the same folder for every run of a stage, and keep `~/.local/state/shakedown`, or shakedown can't continue where it
stopped. On a machine that is thrown away after one run, let `shakedown down STAGE` always follow `shakedown run STAGE`,
also when that failed: nobody can continue it later.
