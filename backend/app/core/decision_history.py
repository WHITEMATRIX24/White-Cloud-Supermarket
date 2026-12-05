from sqlalchemy import select
from sqlalchemy.orm import aliased


def current_decisions(model):
    successor = aliased(model)
    return select(model).where(
        ~select(successor.id).where(successor.previous_id == model.id).exists()
    )
