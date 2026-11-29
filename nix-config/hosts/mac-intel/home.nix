{ ... }:
{
  # Intel Mac: these have no x86_64-darwin build in the pinned inputs.
  modules.ai.opencode.enable = false;
  modules.ai.mcp-servers.enable = false;
}
