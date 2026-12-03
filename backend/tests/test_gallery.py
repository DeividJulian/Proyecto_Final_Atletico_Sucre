"""Gallery photos uploaded from the app: admin only, real images only, public image, file removed on delete."""
import io
from pathlib import Path

import config
from conftest import PARENT_A_PHONE, PARENT_PASSWORD, auth, login

PNG = b"\x89PNG\r\n\x1a\n" + b"\x00" * 64


def _upload(client, token, **form):
    return client.post(
        "/admin/gallery/photo",
        headers=auth(token),
        data=form,
        files={"photo": ("foto.png", io.BytesIO(PNG), "image/png")},
    )


def test_admin_uploads_a_photo_and_the_site_shows_it(client, admin_token):
    created = _upload(client, admin_token, caption="Final del torneo", tag="Torneos")
    assert created.status_code == 201, created.text
    item = created.json()
    # Without a title it uses the tag; the website shows it through the public image endpoint
    assert item["title"] == "Torneos"
    assert item["caption"] == "Final del torneo"
    assert item["media_url"] == f"/public/gallery/{item['id']}/image"

    image = client.get(item["media_url"])
    assert image.status_code == 200
    assert image.content == PNG
    assert "public" in image.headers["cache-control"]

    public = client.get("/public/gallery").json()
    assert public[0]["id"] == item["id"]  # new photos first
    recent = client.get("/admin/gallery/recent", headers=auth(admin_token)).json()
    assert recent[0]["id"] == item["id"]


def test_default_title_when_nothing_is_written(client, admin_token):
    assert _upload(client, admin_token).json()["title"] == "Foto del club"


def test_only_real_images_are_accepted(client, admin_token):
    fake = client.post(
        "/admin/gallery/photo",
        headers=auth(admin_token),
        files={"photo": ("foto.png", io.BytesIO(b"no soy una imagen"), "image/png")},
    )
    assert fake.status_code == 400
    assert "imagen" in fake.json()["detail"]


def test_coaches_and_parents_cannot_upload(client, coach_token, family_a):
    parent_token = login(client, PARENT_A_PHONE, PARENT_PASSWORD)
    assert _upload(client, coach_token).status_code == 403
    assert _upload(client, parent_token).status_code == 403
    assert client.get("/admin/gallery/recent", headers=auth(coach_token)).status_code == 403


def test_deleting_removes_the_file(client, admin_token):
    folder = Path(config.LOCAL_UPLOAD_DIR)
    before = set(folder.glob("gallery/*/*"))
    item = _upload(client, admin_token).json()
    files = list(set(folder.glob("gallery/*/*")) - before)
    assert len(files) == 1

    deleted = client.delete(f"/admin/gallery/{item['id']}", headers=auth(admin_token))
    assert deleted.status_code == 204
    assert not files[0].exists()
    assert client.get(item["media_url"]).status_code == 404


def test_image_of_an_item_without_upload_is_not_found(client):
    assert client.get("/public/gallery/9999/image").status_code == 404
