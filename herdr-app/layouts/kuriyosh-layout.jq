(.. | objects | select(.id == "spaces" and .content.mod == "sheet-side") | .content.mod) = "kuriyosh-spaces"
| if any(.. | objects; .content.mod == "kuriyosh-spaces") then .
  else error("main layout has no sheet-side Spaces block") end
