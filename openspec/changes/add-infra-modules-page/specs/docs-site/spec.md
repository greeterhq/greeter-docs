# Spec Delta

## ADDED Requirements

### Requirement: The Infrastructure modules page publishes each module's terraform-docs
The build SHALL publish a page "Infrastructure modules", linked from the site navigation. For each directory under `modules/` in the greeter-infra-modules clone, in name order, it SHALL show the module name and the content of its `README.md` between `BEGIN_TF_DOCS` and `END_TF_DOCS`, rendered as HTML. A module whose README lacks either marker SHALL fail the build, naming the module.

#### Scenario: Each module's terraform-docs section is listed
- **WHEN** the fixture clone has `modules/network` and `modules/queue`, each README with text before `BEGIN_TF_DOCS`, a section, and text after `END_TF_DOCS`
- **THEN** the page lists `network` then `queue`, each with its section rendered as HTML, and none of the text outside the markers

#### Scenario: The page is linked from the navigation
- **WHEN** the site is built with the fixture clone
- **THEN** the index page and the Infrastructure modules page each have a navigation link to the Infrastructure modules page

#### Scenario: A README without BEGIN_TF_DOCS fails the build and names the module
- **WHEN** `modules/queue/README.md` has no `BEGIN_TF_DOCS` marker, or `modules/queue` has no `README.md`
- **THEN** the build exits non-zero with a message containing `greeter-infra-modules`, `modules/queue` and `BEGIN_TF_DOCS`, and publishes nothing

#### Scenario: A README without END_TF_DOCS fails the build and names the module
- **WHEN** `modules/queue/README.md` has `BEGIN_TF_DOCS` and no `END_TF_DOCS`
- **THEN** the build exits non-zero with a message containing `greeter-infra-modules`, `modules/queue` and `END_TF_DOCS`, and publishes nothing

#### Scenario: A pipe table renders as an HTML table and anchors are dropped
- **WHEN** a module's terraform-docs section contains a Markdown pipe table (header row, separator row, body rows) and raw `<a name="..."></a>` anchors
- **THEN** the page renders an HTML table with `th` header cells and `td` body cells whose text is HTML-escaped, and the anchors are dropped, not shown as text

#### Scenario: A script in a module's docs is escaped
- **WHEN** a module's section contains `<script>alert(1)</script>`
- **THEN** the page contains `&lt;script&gt;` and no `<script>alert(1)</script>`
