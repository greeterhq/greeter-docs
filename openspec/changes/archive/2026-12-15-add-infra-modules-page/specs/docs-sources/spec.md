# Spec Delta

## MODIFIED Requirements

### Requirement: Requirements and scenarios are read from main spec headings
The build SHALL read every `openspec/specs/**/spec.md` in the shallow clones of
greeter-core, greeter-cli, greeter-http, greeter-acceptance and
greeter-infra-modules, and in the greeter-docs checkout being built. The
capability is the directory path relative to `openspec/specs/`. Each
`### Requirement:` heading is a requirement, and each `#### Scenario:` heading
is a scenario of the requirement above it. Both are slugged by the shared rule.

#### Scenario: Headings in a nested capability are read
- **WHEN** a fixture clone of greeter-cli has `openspec/specs/tooling/live-docs-traceability/spec.md` with two `### Requirement:` headings, each followed by `#### Scenario:` headings
- **THEN** the source returns capability `tooling/live-docs-traceability`, both requirement slugs in file order, each with its own scenario slugs, and the spec file path

#### Scenario: Other heading levels are not requirements
- **WHEN** a fixture `spec.md` has `## Requirements`, `##### Note` and a fenced code block containing `### Requirement: Fake`
- **THEN** none of them is returned as a requirement or scenario

#### Scenario: A greeter-infra-modules requirement appears in the coverage pages
- **WHEN** the fixture clone `spec/fixtures/repos/greeter-infra-modules` and its fixture trace, where every requirement has a passed result, are built
- **THEN** the greeter-infra-modules repo page lists each of its requirements with its scenarios and latest result, and the index lists greeter-infra-modules with its coverage

#### Scenario: An uncovered greeter-infra-modules requirement fails the build
- **WHEN** a greeter-infra-modules requirement on main has no passed result in its trace, or the repo has no trace
- **THEN** the build exits non-zero with a message containing `greeter-infra-modules`, the capability, the requirement slug and the spec file path, as it does for any other producer repo
