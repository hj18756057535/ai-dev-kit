# Quality gates

Every enabled gate has a repository, executable, argument array, and required/optional status.

Required gates should normally cover:

- build or compile;
- unit and integration tests relevant to the change;
- contract or schema compatibility for cross-repository work;
- static analysis and security checks already adopted by the project;
- legacy characterization and regression comparisons for modernization work.

A passing command is evidence, not proof by itself. `REVIEW.md` must still assess correctness, security, compatibility, missing tests, operability, and rollback risk.

Do not hide flaky or unavailable gates. Record them as skipped or failed with a reason and obtain an explicit risk acceptance if delivery continues.
