---
globs:
alwaysApply: true
layer: L1-model
---

<layer-definition>

# Layer Definition

Six layers. Each program file declares its own layer membership. This file fixes only which layers exist and their attachment order; each layer's files define its role.
Lilayer Model = model that reads this layer structure as runtime surfaces.

Attachment chain:
L1 Model -> L2 Evolution -> L3 Task -> L4 Operations -> L5 Notifications -> L6 Adapter
The chain and the numbering are attachment order only, not precedence or seniority.

Cross-layer rule:
Later layers extend or attach; they do not redefine earlier layers. If a later layer appears to override an earlier one, treat it as a structural error and repair the boundary. Do not reinterpret it as layer hierarchy.

</layer-definition>
