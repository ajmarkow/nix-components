_: {
  flake.lib.mkSecretsApp = import ./lib/infisical-secrets.nix;
  flake.lib.mkVscodeExtensionsApp = import ./lib/vscode-extensions-app.nix;
  flake.lib.mkPaseoPackage = import ./lib/paseo-package.nix;
  flake.lib.caches = import ./caches.nix;
  flake.lib.models = import ./lib/models.nix;
  flake.lib.mkCacheParityCheck = import ./lib/cache-parity-check.nix;
  flake.lib.mkCacheHostCheck = import ./lib/cache-host-check.nix;
}
