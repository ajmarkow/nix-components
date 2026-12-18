# Default LLM for every agent and service. Edit here to swap models.
# Consumers: modules/opencode.nix, and nix-server (papra, n8n) through
# nix-components.lib.models.
{
  openrouter = {
    model = "mistralai/mistral-5-flash";
    # OpenRouter endpoint slug to pin (provider[/variant]). The model ID
    # alone also routes to other endpoints of the model, for example the
    # pricier mistral/zdr endpoint. Set to null to let OpenRouter pick.
    endpoint = "mistral/contributor";
  };
}
