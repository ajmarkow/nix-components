---
name: bump-paseo
description: Use when asked to update, bump, or upgrade the paseo version (e.g. "update paseo to 0.20.2") across nix-components, nix-server, and nix-mac.
---

# Bump paseo

The paseo version is pinned once, in nix-components. nix-server and nix-mac follow it with `paseo.follows = "nix-components/paseo"`. Never pin a version in a downstream repo.

## Steps

1. **Check the tag exists.** `git ls-remote --tags https://github.com/getpaseo/paseo v<X.Y.Z>`.
2. **Use a worktree of nix-components** off `origin/main`. The primary checkout may sit on another branch.
3. **Edit the pin.** In `flake.nix`, change `paseo.url = "github:getpaseo/paseo/v<old>"` to the new tag.
4. **Update only that input.** `nix flake update paseo`. Never update all inputs. Never bump `nixpkgs`.
5. **Get the real npm deps hash.** Some release tags ship a stale `nix/npm-deps.hash`. Build only the fixed-output derivation: `nix build --no-link "github:getpaseo/paseo/v<X.Y.Z>#default.npmDeps"`. On a mismatch, copy the `got:` hash. If it builds with no mismatch, use the hash in the tag's `nix/npm-deps.hash`. Run it in the background. It takes minutes.
6. **Update the hash in each host repo.** nix-server: `npmDepsHash` in the `mkPaseoPackage` call in `modules/paseo/_daemon.nix`. nix-mac: `npmDepsHash` in `aj-modules/darwin/system/paseo.nix` (same value as nix-server; it feeds both the CLI and the desktop override). Also update the hash noted in the header of `lib/paseo-package.nix`.
7. **Check.** `nix flake check --no-build` in nix-components. Never run a full build to prove installability.
8. **PR to `main`** in nix-components. Merge after CI passes.
9. **Deploy downstream.** Follow the `deploy-nix-components` skill: bump only the `nix-components` input in nix-server, nix-mac, and nix-pixelbook. Commit `flake.lock` together with the new hash in the same PR.
10. **Verify.** Watch the GitHub Actions deploy run for each repo. Confirm `paseo --version` shows the new version after deploy.

## Gotchas

- The hash override goes through the inner `npmDeps` derivation, not `paseo.override { npmDepsHash }` (see `lib/paseo-package.nix`).
- A wrong hash breaks the build on purpose. Never guess one.
- Never restart the paseo daemon. Tell the user to restart it after deploy if needed.
- Never rebuild locally. CI deploys.
