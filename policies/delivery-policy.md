# Delivery policy

1. Keep every task traceable to a requirement source and revision.
2. Do not begin broad implementation before spec, design, and plan approvals are recorded.
3. Do not let an agent record an approval for a human.
4. Keep implementation changes reviewable and reversible; split unrelated work.
5. Require explicit approval for destructive migrations, new production dependencies, security-boundary changes, public API breaks, and irreversible external actions.
6. Store reproducible verification evidence, including commands, exit codes, environment assumptions, and log paths.
7. Preserve current observable behavior during legacy refactoring unless an approved requirement states otherwise.
8. Keep final merge, deployment, and acceptance decisions with a developer.
