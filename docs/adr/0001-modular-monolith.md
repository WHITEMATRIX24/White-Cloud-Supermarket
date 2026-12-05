# ADR 0001: Modular monolith

Status: Accepted

Use one FastAPI deployable with strict internal domain boundaries. Modules own their tables and expose service interfaces; other modules must not directly manipulate their tables or repositories. This keeps transactional workflows simple while allowing later extraction if independently justified.
