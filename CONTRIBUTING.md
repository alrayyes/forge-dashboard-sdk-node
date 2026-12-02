# Contributing

## Requirements

- [Bun](https://bun.sh) 1.4.3 — pinned via `packageManager` in
  `package.json` and `oven-sh/setup-bun` in CI. The mutation runner
  (`@hughescr/stryker-bun-runner`) refuses to start below bun 1.4.0, so
  bump the pin together with the runner. `bun.lock` stays on
  `lockfileVersion: 1`; check `bun install --frozen-lockfile` after any
  bump, since a bot's bundled Bun may rewrite the lockfile format.
- [lefthook](https://github.com/evilmartians/lefthook). `bun install` then
  `lefthook install` once, after cloning.
- [Docker](https://www.docker.com/), for gitleaks only: the hooks run it from the
  image pinned in `.github/workflows/gitleaks.yml` through `scripts/hook-tool.sh`,
  so nothing else is installed and the hook fails if Docker is missing. The
  `pre-commit` and `pre-push` hooks scan for secrets with it, and the
  `gitleaks` workflow runs the same scan in CI.

Bun is the runtime here, not just the package manager. A Node/Bun toolchain is
already on any machine doing this language's work, so hooks and CI run the
project's own commands natively; Docker is needed for gitleaks alone.

## Building and testing

```sh
bun run typecheck
bun test
bun x @biomejs/biome check .
bun run build
```

`lefthook run pre-push` runs the same set (plus `sort-package-json --check` and a
gitleaks scan of the whole history), so that's the one command to run before opening a pull request.

## Published reports

`.github/workflows/docs.yml` runs the tests with coverage and assembles the
reports on every pull request, so a broken step fails before the merge. A push
to `main` publishes the results next to the API reference, under
`/reports/` (`tests/junit.xml`, `coverage/index.html`,
`coverage/coverage.xml` in Cobertura format, `coverage/lcov.info`). A red
test run stops the job before anything is deployed, and a step after the
deploy fetches the live `coverage.xml` to check it's served. To build the same tree
locally you need `lcov_cobertura` (`pip install lcov_cobertura`) and
`genhtml` (the `lcov` package):

```sh
bun run test:ci
./hack/assemble-reports.sh
```

## Regenerating the types

`src/generated/schema.ts` is generated from `openapi/openapi.yaml` by
[openapi-typescript](https://openapi-ts.dev/) -- never hand-edit it. The spec
itself is pinned to a commit of
[alrayyes/forge-dashboard](https://github.com/alrayyes/forge-dashboard)
recorded in `openapi/SPEC_COMMIT`; `.github/workflows/regenerate.yml` bumps
that pin whenever forge-dashboard's own CI reports its spec changed (a
`repository_dispatch` sent on merge to its main), or weekly as a fallback
if that dispatch is ever missed. To do it by hand:

```sh
./hack/fetch-spec.sh
bun run generate
```

Diff `openapi/openapi.yaml` (not the generated types) to decide whether a
change needs a major, minor or patch bump: versioning tracks the contract,
not the commits, and a purely additive spec change can still rewrite every
generated file. `.github/workflows/
regenerate.yml` already does this automatically with `oasdiff`, picking
`feat`/`fix` and adding a `BREAKING CHANGE:` footer as needed; a manual
regeneration should classify the diff the same way before writing the
commit message by hand.

## Why openapi-typescript + openapi-fetch

`openapi-generator`'s generic TypeScript templates were considered and
rejected: its per-language templates are inconsistent in idiom quality, and
the generated TypeScript reads like every other language's client with the
syntax swapped rather than like hand-written TS. `openapi-typescript`
(types only, no runtime) plus `openapi-fetch` (a ~6&nbsp;KB typed wrapper
around the platform `fetch`) produces a client that's genuinely idiomatic
and has almost no dependency weight of its own. Generating the types keeps
them from drifting from the spec, while the client behaviour on top
(retries, auth, error typing) stays hand-written where a generator's
output would be generic.

`src/generated/schema.ts` is the generated boundary -- types only. Every
other file under `src/` (the client wrapper, auth, retry, error typing) is
hand-written on top of it and is what the test suite actually covers;
testing the generated type mapping again would just be testing
openapi-typescript, not this SDK. Unlike `pipeline-analytics-sdk-node`
(the sibling this repo is modeled on), there's no `pagination.ts` here --
forge-dashboard's API has no paginated list endpoint to wrap (its
dashboard snapshot is returned whole), so there's nothing to write an
iterator over.

## Known-pending secrets

Three repo secrets aren't set yet, matching every other new repo in this
account at this stage -- affected jobs stay red until they're added, which
is expected, not a bug to work around:

- `RELEASE_TOKEN` -- a real-identity PAT `.github/workflows/release.yml`
  and `regenerate.yml` need (a `GITHUB_TOKEN`-authored PR can't self-merge
  and its checks can come back empty -- see either workflow's own comment).
- `NPM_TOKEN` -- an npmjs.org automation token `release.yml`'s `publish`
  job needs to actually publish. The GitHub Packages publish in the same
  job needs no separate token (`GITHUB_TOKEN` already covers it).
- `CODECOV_TOKEN` -- kept out of the required `test` job specifically so
  its absence can't block every merge (`ci.yml`'s own comment).

## Commits and releases

Commit messages follow [Conventional
Commits](https://www.conventionalcommits.org/), linted by commitlint on
`commit-msg`. Merging to `main` is what
[release-please](https://github.com/googleapis/release-please) reads to keep
an open release pull request with the next version and changelog; merging
that pull request tags the release and publishes the package to npm.

## Branching

Every change lands through a pull request; nothing is pushed straight to
`main`.

## Dependency advisories

Two jobs share the work, both through
[advisory-scan](https://github.com/alrayyes/advisory-scan). The `audit` job in
`ci.yml` runs `bun audit` on a pull request and on its base, and fails only on
advisories the pull request adds, so an advisory published overnight doesn't
turn unrelated pull requests red. It runs when a manifest or lockfile
changes, and on every push to `main`. `advisory-scan.yml` audits `main`
daily, on every push that changes a manifest or lockfile, and on demand, and
keeps one open issue titled "Dependency advisories" listing what it finds. It
closes that issue when the audit is clean. There's no ignore list: an advisory
with no fix stays in that issue until one ships.
