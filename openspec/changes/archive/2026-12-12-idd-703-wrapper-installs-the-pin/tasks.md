## 1. Wrapper

- [x] 1.1 Pinned asset from its fixed address; newest release from the redirect; no API request
- [x] 1.2 An older binary is not started when the pin could not be installed here
- [x] 1.3 Lock wait 20 s
- [x] 1.4 The download in a background process
- [x] 1.5 The asset in parts, with its checksum

## 2. Tests

- [x] 2.1 Test: a failed download does not start the older binary (`scripts/tests/plugin-wrapper-test.sh`)
- [x] 2.2 Test: an unreleased pin still starts the installed binary
- [x] 2.3 Test: no case asks api.github.com
- [x] 2.4 The cases whose outcome changed (9, 10, 23, 27, 33, 41)

## 3. Texts

- [x] 3.1 Rules file, changelogs
