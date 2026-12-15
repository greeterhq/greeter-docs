# greeter-infra-modules fixture clone

A trimmed copy of greeterhq/greeter-infra-modules at commit
22d4f20c3f53f831cacaaf26b21cbf2da6e91d0d (`main`), the head commit of `ci.yml`
run 49411273418. It holds only what greeter-docs reads: every
`openspec/specs/**/spec.md` and every `modules/<name>/README.md`, copied
byte-for-byte from a `git clone` checked out at that commit on 2026-12-14.
Refresh it only in a separate change.
