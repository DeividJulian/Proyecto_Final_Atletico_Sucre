"""Gallery photos uploaded from the app (camera or phone gallery), already compressed by the app.

The file store is private, so the website does not link the file: it shows /public/gallery/{id}/image, which
answers the file (local) or a short-lived signed URL (Supabase). Ordering and editing stay on the website.
"""
import logging

from fastapi import UploadFile
from fastapi.responses import Response
from sqlalchemy.orm import Session

from models import GalleryItem
from repositories import GalleryRepository
from services.errors import NotFound
from services.storage import FileStorage, get_storage, new_key, read_image

logger = logging.getLogger("atletico.gallery")

DEFAULT_TITLE = "Foto del club"
PUBLIC_IMAGE_PATH = "/public/gallery/{id}/image"
# Uploaded photos never change (a new photo is a new item), so browsers may keep them a while
PUBLIC_CACHE = "public, max-age=240"


class GalleryService:
    def __init__(self, session: Session, storage: FileStorage):
        self.session = session
        self.storage = storage
        self.repository = GalleryRepository(session)

    async def upload(self, upload: UploadFile, title: str | None, caption: str | None, tag: str | None) -> GalleryItem:
        data, content_type = await read_image(upload)
        clean_tag = (tag or "").strip()[:40] or None
        item = GalleryItem(
            title=((title or "").strip() or clean_tag or DEFAULT_TITLE)[:120],
            caption=(caption or "").strip()[:300] or None,
            tag=clean_tag,
            media_type="image",
            media_url="",
            # New photos first on the website (the admin can reorder them there)
            display_order=-1,
        )
        self.repository.add(item)
        self.session.flush()
        key = new_key(f"gallery/{item.id}", content_type)
        self.storage.save(key, data, content_type)
        item.storage_key = key
        item.media_url = PUBLIC_IMAGE_PATH.format(id=item.id)
        try:
            self.session.commit()
        except Exception:
            self.session.rollback()
            self.storage.delete(key)
            raise
        return item

    def recent(self, limit: int = 30) -> list[GalleryItem]:
        items = sorted(self.repository.list(), key=lambda g: g.id, reverse=True)
        return items[:limit]

    def image_response(self, item_id: int) -> Response:
        item = self.repository.get(item_id)
        if item is None or not item.storage_key:
            raise NotFound("No encontramos esa imagen.")
        response = self.storage.response(item.storage_key)
        response.headers["Cache-Control"] = PUBLIC_CACHE
        return response


def delete_gallery_file(item: GalleryItem) -> None:
    """After deleting a gallery item: remove its uploaded file (a failure only leaves an orphan file)."""
    if not item.storage_key:
        return
    try:
        get_storage().delete(item.storage_key)
    except Exception:  # noqa: BLE001 - the row is already gone; log and move on
        logger.exception("Could not delete gallery file %s", item.storage_key)
