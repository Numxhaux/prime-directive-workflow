---
name: feedback-destructive-commands
description: "Before any command that can drop or recreate data, print exactly what it will touch"
metadata:
  type: feedback
---

Test fixtures and migration tools often drop and recreate the databases named in their connection strings. Before running one, print the database names, hosts and paths it will touch, and make sure they are test-only names.

**Why:** reusing the application's connection strings for a test run wipes the dev data.

**How to apply:** when overriding config for tests, change only the host and keep the test database names from the test settings file.
