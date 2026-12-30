"""Remember the product presented when adding an item to a customer cart."""
from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects.postgresql import JSONB

revision = "0047_cart_display"
down_revision = "0046_pack_recovery"
branch_labels = None
depends_on = None


def upgrade():
    op.add_column("cart_items", sa.Column("display_snapshot", JSONB(), nullable=True))


def downgrade():
    op.drop_column("cart_items", "display_snapshot")
