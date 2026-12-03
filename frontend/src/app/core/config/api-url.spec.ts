import { API_URL, mediaUrl } from './api-url';

describe('mediaUrl', () => {
  it('serves photos uploaded from the app through the API', () => {
    expect(mediaUrl('/public/gallery/7/image')).toBe(`${API_URL}/public/gallery/7/image`);
  });

  it('keeps website files and full URLs as they are', () => {
    expect(mediaUrl('/img/galeria/final.jpg')).toBe('/img/galeria/final.jpg');
    expect(mediaUrl('https://example.com/foto.jpg')).toBe('https://example.com/foto.jpg');
  });
});
