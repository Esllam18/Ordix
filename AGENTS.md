# Ordix engineering rules
- Work in vertical slices: API, persistence when needed, Flutter, tests and documentation together.
- Feature-based Clean Architecture; domain code must not import UI, HTTP or ORM implementations. Avoid ceremonial layers for trivial features.
- FastAPI modular monolith; routers translate transport to use cases; enforce authorization server-side.
- Shared SIGNAL design tokens; no feature-specific hard-coded brand colors. Responsive by available width; test keyboard, pointer, touch, RTL and text scaling before claiming platform support.
- No secrets, private documents, production dumps or real customer data in this public Git repository. Synthetic fixtures only.
- Use local quality gates; do not add GitHub Actions unless the owner approves. Never claim unrun tests passed.
- Small coherent commits; no force push or unrelated refactor. Document architectural decisions.
- Stop before implementing scope/contract business rules until owner confirms examples, lifecycle, calculations and constraints.
