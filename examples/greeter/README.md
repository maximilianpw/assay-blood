# greeter

A tiny app to try shakedown on. [app/worker.sh](app/worker.sh) answers requests that are put into a folder. Its stage is
that folder and the running program, so nothing here needs an account, and it all takes a few seconds.

[shakedown.toml](shakedown.toml) starts it, waits until it is ready, asks it two things, and removes it. Run these
commands in this folder, with `shakedown` on your `PATH`. You need `setsid`, which is part of util-linux.

## 1. Prove it

```console
$ shakedown run demo
```

Every step passes, and shakedown removes the stage. In the output, the password that [ops/start.sh](ops/start.sh) prints
is hidden, because the script had put it into `$SHAKEDOWN_SECRETS` before. `it is ready` first says `not yet` and is
asked again.

## 2. Break the app

```console
$ sed -i 's/Hello, /Hello /' app/worker.sh
$ shakedown run demo
…
✗ it greets people by name  0.2s  asked as Ada, got: Hello Ada!
```

The build is refuted, and the exit status is 1. The stage is still up, so you can look at it. Running it again is
refused, because nothing changed:

```console
$ shakedown run demo
shakedown: this build was already refuted at 2026-12-24T23:33:47.814Z by "it greets people by name": asked as Ada, got: Hello Ada!
Build 74f251abfd7d can't pass until it changes. If the check itself was wrong, repeat it with --again.
```

## 3. Fix it

```console
$ sed -i 's/Hello /Hello, /' app/worker.sh
$ shakedown run demo
```

This is another build, so shakedown goes through all steps with it. `ops/start.sh` replaces what the broken one left.

## 4. Stop it and go on

Press Ctrl-C while it waits for the worker. You have about a second; if you were too late, run `shakedown down try-1`
and start again.

```console
$ shakedown run try-1
▸ start the worker
…
   … not yet: still starting
^C
$ shakedown status
greeter demo                         removed   proved, build 00def75d6a4f, opened 2026-12-24T23:33:48.160Z
greeter try-1                        STILL UP  stopped, build 00def75d6a4f, opened 2026-12-24T23:41:12.004Z
$ shakedown run --keep try-1
✓ start the worker (passed before)
…
```

The worker isn't started a second time. `--keep` left this stage up, so remove it yourself:

```console
$ shakedown down try-1
```
