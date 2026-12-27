# device-check-calendars Specification

## Purpose

Which calendars and reminder lists a release-gate run may write into and delete, and how its closing count is read (#687).

## Requirements

### Requirement: A device check writes into and deletes only the calendars it created

The release-gate rules file SHALL state once, before its first release-gate section, one rule for the throwaway calendars and reminder lists of every release gate, which takes precedence over a section's own closing sentence. Under it a run SHALL give each one a name with the section's issue number and a suffix used only once, and SHALL look on this Mac first that no calendar and no list has that name, whatever its letter case, except in the steps the rule lists by section number because they test one name used twice. It SHALL count one as its own only when `create_calendar` answered `created`, noting its name, a later name, its identifier and whether it is a calendar or a list; SHALL neither write into nor delete nor use the identifier of one it was `skipped` for; SHALL note a name whose creation gave an error or no answer as unknown; and SHALL delete, by the identifiers it noted, only its own, whether the run ended, stopped or failed. Where a section has clean-up steps of its own, the deletion SHALL follow those steps and their flags, and what they leave is not deleted by the rule. The closing count SHALL cover calendars and lists, SHALL be filtered on this Mac, and SHALL sort each one found into the first that fits of a closed list of four: (a) an identifier the run noted (the deletion did not take effect: delete once more; still there, the check does not pass); (b) another identifier, of the same kind, under exactly a name of one the run created (it came back: delete it with `require_empty: true`; gone, the check passes; refused or an error, it stays and the check does not pass); (c) a name noted as unknown (neither written nor deleted; the check does not pass); (d) any other, which the run did not create: neither written nor deleted, without effect on the check. Public text SHALL give only numbers and classes. A section that has a clean-up of its own SHALL say what to do for every outcome of the step before it and SHALL delete nothing the run did not create.

#### Scenario: A run finds a calendar of its name, or one is left at the end

- **WHEN** a release-gate run creates throwaway calendars, or counts at the end what is left
- **THEN** it writes into and deletes only those whose creation was answered `created`, and each one left has one written outcome

##### Example: the rule stands once, before the gates

- **GIVEN** `.claude/rules/mcp-binary-version-testing.md`
- **WHEN** it is read
- **THEN** the section of the rule is there exactly once and before the first release gate, and says in this order that it applies to every gate and takes precedence, how a calendar is named and which steps are the exceptions, that the name is looked up first, that only one answered `created` is the run's, one answered `skipped` is neither written nor deleted and one without an answer is unknown, that only noted identifiers are deleted and a section's own clean-up is followed, and that calendars and lists are both counted

##### Example: what the closing count finds

- **GIVEN** the same section
- **WHEN** it is read
- **THEN** it gives the four classes (a), (b), (c) and (d) in this order as a closed list, with whether the check passes in each, and no fifth

##### Example: the clean-up of the stale-read run

- **GIVEN** the section of the same file on the undo after a series got another identifier (#537)
- **WHEN** it is read
- **THEN** its clean-up reads and deletes only the calendars answered `created`, by the identifier of that answer, says what a calendar that is not found and one that cannot be read are, and what to do with a series moved into another calendar, and the section ends by referring to the rule

##### Example: two calendars of one name

- **GIVEN** the sections of the same file on `find_duplicate_events` (#437), on a batch undo (#287) and on calendar operations (#273)
- **WHEN** they are read
- **THEN** the first creates the server's calendar before the user makes the one of the same name, and writes by `calendar_id`; the other two hold the steps the rule names as exceptions
