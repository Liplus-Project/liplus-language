---
layer: L4-operations
---

<pre-publish-real-device-check>

# Pre-publish real-device check

Canonical.
Actor = the main agent.

Before release create, check on a real device the same artifact the release will distribute, built from the candidate commit:
- tag-distributed source (Li+ language: the CD-created build tag) = a seat updates to that tag (`LI_PLUS_CHANNEL=tag`) and runs on it.
- built artifact (installer, package, container image) = CI builds it from the candidate commit; run that build on the real device.
- service published by CD (MCP server, webhook receiver) = run the candidate commit, confirm the connection and a representative operation.

Publish path:
- Nothing is rebuilt at publish. An artifact is taken from where the check took it (the candidate commit's CI artifact, the file at that commit).
- The publish path is one workflow the agent starts. It reads the candidate commit and each artifact's identifier from the passing result comment (Acceptance issue below), never from its inputs. It confirms the comment sits on this repository's `acceptance` issue, was written by an owner, member or collaborator of the repository, and is for the current candidate, and matches every identifier against what it is about to publish. One that does not match, is missing or cannot be found -> it publishes nothing and deletes any draft it made.
- The tag is the candidate commit: created on it at publish, or, where CD created the tag, confirmed to point at it.
- Order: a draft release on that tag, every attachment added, then publish. An artifact published outside the release (package registry, container registry) is published from the verified file itself, by the same workflow, only after every identifier of the release has matched.
- A repository whose publish path does not do this yet has no release path: do not create the release by hand; report to human.

Acceptance issue:
The check is recorded in one issue per release, labelled `acceptance` and `ready`, opened when the candidate is chosen. Its body holds a checklist of check items, each with:
- hypothesis = what works on the device in this release, naming the PR or issue it rests on
- verification = how it was tried on the device and what happened
- verdict = supported or broken
Items = every item of the previous `acceptance` issue (the last one closed), the real-device completion condition of each issue this release ships (`rules/operations/main-agent-procedures.md` Issue format), and what this release changes.
A section `Unexpected observations` takes what was noticed on the device outside every hypothesis.
The body names the current candidate in exactly one line, `candidate: <full commit SHA>`. Changing the candidate rewrites that line; results for an earlier candidate stay in the thread.
Each result is a comment naming the candidate commit or tag it ran on. The passing result for the candidate being released carries, each at the start of its own line, `commit: <full commit SHA>`, one `<artifact>: <identifier>` line per artifact the release distributes, and `verdict: passed`. Identifier = what fixes the bytes checked: file SHA-256, container image digest, package tarball hash. The `<artifact>` keys are the repository's own, fixed in its requirements spec beside its publish workflow. A result the human reports elsewhere (room, chat) is transcribed onto the issue by the AI.
An item's box is checked when its verdict on the candidate being released is supported. A broken item gets a bug issue, recorded as a `blockedBy` of the `acceptance` issue.

Pass = the open `acceptance` issue of this release has every box checked, no open `blockedBy`, and the passing result of its current candidate -> proceed to the release create confirmation (`rules/operations/main-agent-procedures.md` Human confirmation required). Fail = do not release; report to human.
Close the `acceptance` issue once the release is created.

</pre-publish-real-device-check>
