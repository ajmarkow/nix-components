# Espanso as one import per host: install, service, and the S3 match sync.
# OS-level rather than a homeModule because Wayland needs a capability
# wrapper only NixOS can grant; each side injects home.nix for the rest.
{
  darwin = ./darwin.nix;
  nixos = ./nixos.nix;
}
