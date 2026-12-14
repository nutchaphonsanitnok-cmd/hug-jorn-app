// Vercel Serverless Function: /api/places
// ตั้งค่า Environment Variable ชื่อ GOOGLE_MAPS_API_KEY ใน Vercel Project Settings
export default async function handler(req, res) {
  res.setHeader('Access-Control-Allow-Origin', '*');
  res.setHeader('Access-Control-Allow-Methods', 'POST, OPTIONS');
  res.setHeader('Access-Control-Allow-Headers', 'Content-Type');

  if (req.method === 'OPTIONS') {
    return res.status(200).end();
  }
  if (req.method !== 'POST') {
    return res.status(405).json({ error: 'Method not allowed' });
  }

  const apiKey = process.env.GOOGLE_MAPS_API_KEY;
  if (!apiKey) {
    return res.status(503).json({
      error: 'GOOGLE_MAPS_API_KEY is not configured in Vercel Environment Variables',
    });
  }

  try {
    const body = typeof req.body === 'string' ? JSON.parse(req.body) : req.body;
    const action = body?.action;

    let endpoint;
    let payload;

    if (action === 'nearby') {
      const lat = Number(body?.lat);
      const lng = Number(body?.lng);
      const radius = Math.min(Math.max(Number(body?.radius) || 200, 50), 2000);
      const maxResultCount = Math.min(Math.max(Number(body?.limit) || 4, 1), 10);
      if (!Number.isFinite(lat) || !Number.isFinite(lng)) {
        return res.status(400).json({ error: 'Invalid lat/lng' });
      }
      endpoint = 'https://places.googleapis.com/v1/places:searchNearby';
      payload = {
        locationRestriction: {
          circle: {
            center: { latitude: lat, longitude: lng },
            radius,
          },
        },
        rankPreference: 'DISTANCE',
        maxResultCount,
        languageCode: 'th',
      };
    } else if (action === 'search') {
      const query = typeof body?.query === 'string' ? body.query.trim() : '';
      if (!query) {
        return res.status(400).json({ error: 'Missing query' });
      }
      endpoint = 'https://places.googleapis.com/v1/places:searchText';
      payload = {
        textQuery: query,
        languageCode: 'th',
        regionCode: 'TH',
        pageSize: 6,
      };
      const biasLat = Number(body?.biasLat);
      const biasLng = Number(body?.biasLng);
      if (Number.isFinite(biasLat) && Number.isFinite(biasLng)) {
        payload.locationBias = {
          circle: {
            center: { latitude: biasLat, longitude: biasLng },
            radius: 15000.0,
          },
        };
      }
    } else {
      return res.status(400).json({ error: 'Invalid action' });
    }

    const upstream = await fetch(endpoint, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'X-Goog-Api-Key': apiKey,
        'X-Goog-FieldMask':
          'places.displayName,places.formattedAddress,places.shortFormattedAddress,places.location',
      },
      body: JSON.stringify(payload),
    });

    const text = await upstream.text();
    res.status(upstream.status);
    res.setHeader('Content-Type', 'application/json; charset=utf-8');
    return res.send(text);
  } catch (err) {
    return res.status(500).json({ error: String(err) });
  }
}
