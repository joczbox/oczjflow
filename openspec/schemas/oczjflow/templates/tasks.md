<!--
  [P] marks tasks eligible for parallel execution. Add [P] only when a task
  touches different files from other [P] tasks in the group, has no dependency
  on prior tasks in the group, and can safely execute without ordering
  constraints. Do not add [P] when tasks modify the same file.
-->

## 1. <!-- Task Group -->

- [ ] 1.1 <!-- sequential task -->
- [ ] 1.2 [P] <!-- parallel task, different file -->
- [ ] 1.3 [P] <!-- parallel task, different file -->

## 2. <!-- Task Group -->

- [ ] 2.1 <!-- task description -->
