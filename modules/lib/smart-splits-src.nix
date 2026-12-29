# smart-splits.nvim v3 moved WezTerm support into the separate, unstable
# smart-splits-nvim/backend-wezterm plugin. Stay on the last v2 release, for
# both the Neovim plugin and the WezTerm plugin, until that backend settles.
{ fetchFromGitHub }:
fetchFromGitHub {
  owner = "smart-splits-nvim";
  repo = "smart-splits.nvim";
  rev = "v2.1.1-final";
  hash = "sha256-HyTn+sT70BpPSEVWpPrsB5PRcOD23aAn3JdUDp031Fw=";
}
