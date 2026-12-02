const DEFAULT_SHIPX_BASE_URL = 'https://api-shipx-pl.easypack24.net';

let cachedOrganizationId = null;

function getShipxToken() {
  return String(process.env.INPOST_SHIPX_TOKEN || '').trim();
}

function getGeowidgetToken() {
  return String(process.env.INPOST_GEOWIDGET_TOKEN || '').trim();
}

function getShipxBaseUrl() {
  return String(process.env.INPOST_API_BASE_URL || DEFAULT_SHIPX_BASE_URL)
    .trim()
    .replace(/\/$/, '');
}

function isInpostConfigured() {
  return Boolean(getShipxToken());
}

function isInpostProvider(deliveryProvider) {
  return deliveryProvider === 'inpost_paczkomat' || deliveryProvider === 'inpost_kurier';
}

function splitFullName(fullName) {
  const clean = String(fullName || '').trim().replace(/\s+/g, ' ');
  if (!clean) {
    return { first_name: 'Czytelnik', last_name: 'Czytella' };
  }
  const parts = clean.split(' ');
  if (parts.length === 1) {
    return { first_name: parts[0], last_name: '-' };
  }
  return {
    first_name: parts[0],
    last_name: parts.slice(1).join(' '),
  };
}

function normalizePolishPhone(phone) {
  const digits = String(phone || '').replace(/[^\d]/g, '');
  if (digits.length === 11 && digits.startsWith('48')) {
    return digits.slice(2);
  }
  return digits;
}

function parseCourierAddress(addressText, postalCityText = '') {
  const rawAddr = String(addressText || '').trim();
  const rawPostalCity = String(postalCityText || '').trim();
  const combined = [rawAddr, rawPostalCity].filter(Boolean).join(', ');

  // Extract Polish postal code NN-NNN
  const postalMatch = combined.match(/\b(\d{2}-\d{3})\b/);
  const post_code = postalMatch ? postalMatch[1] : '00-001';

  // Split street part and city part by comma if available
  const parts = rawAddr.split(',').map(p => p.trim()).filter(Boolean);
  let streetPart = parts[0] || rawAddr || 'Główna 1';
  let cityPart = parts.slice(1).join(' ') || rawPostalCity || 'Warszawa';

  // Remove postal code and "ul." prefix from street/city parts
  streetPart = streetPart.replace(/^(ul\.|al\.|pl\.|os\.)\s*/i, '').trim();
  cityPart = cityPart.replace(/\b\d{2}-\d{3}\b/g, '').trim() || 'Warszawa';

  // Extract building and optional flat number at end of streetPart (e.g. "Marszałkowska 10/5" or "Marszałkowska 10 m. 5")
  let street = streetPart;
  let building_number = '1';
  let flat_number = '';

  const streetNumMatch = streetPart.match(/^(.+?)\s+(\d+[a-zA-Z]?)(?:\s*(?:\/|m\.?|lok\.?)\s*(\d+[a-zA-Z]?))?$/i);
  if (streetNumMatch) {
    street = streetNumMatch[1].trim();
    building_number = streetNumMatch[2].trim();
    flat_number = (streetNumMatch[3] || '').trim();
  }

  const address = {
    street: street || 'Główna',
    building_number,
    city: cityPart,
    post_code,
    country_code: 'PL',
  };
  if (flat_number) {
    address.flat_number = flat_number;
  }
  return address;
}

function extractShipxErrorMessage(payload, fallback) {
  if (!payload || typeof payload !== 'object') return fallback;
  if (typeof payload.message === 'string' && payload.message.trim()) {
    return payload.message.trim();
  }
  if (payload.details && typeof payload.details === 'object') {
    const firstKey = Object.keys(payload.details)[0];
    if (firstKey) {
      const val = payload.details[firstKey];
      const msg = Array.isArray(val) ? val.join(', ') : JSON.stringify(val);
      return `${firstKey}: ${msg}`;
    }
  }
  if (typeof payload.error === 'string' && payload.error.trim()) {
    return payload.error.trim();
  }
  return fallback;
}

async function shipxFetch(path, options = {}) {
  const token = getShipxToken();
  if (!token) {
    throw new Error('Brak skonfigurowanego tokenu INPOST_SHIPX_TOKEN.');
  }

  const url = `${getShipxBaseUrl()}${path}`;
  const headers = {
    Authorization: `Bearer ${token}`,
    ...(options.headers || {}),
  };
  if (options.body && !headers['Content-Type']) {
    headers['Content-Type'] = 'application/json';
  }

  const res = await fetch(url, {
    ...options,
    headers,
  });

  if (!res.ok) {
    let errBody = null;
    try {
      errBody = await res.json();
    } catch (_) {
      errBody = null;
    }
    const msg = extractShipxErrorMessage(errBody, `Błąd InPost ShipX (HTTP ${res.status})`);
    const err = new Error(msg);
    err.status = res.status;
    err.payload = errBody;
    throw err;
  }

  return res;
}

async function resolveOrganizationId() {
  const envOrgId = String(process.env.INPOST_ORGANIZATION_ID || '').trim();
  if (envOrgId) return envOrgId;
  if (cachedOrganizationId) return cachedOrganizationId;

  const res = await shipxFetch('/v1/organizations');
  const data = await res.json();
  const items = Array.isArray(data.items) ? data.items : (Array.isArray(data) ? data : []);
  if (!items.length || !items[0].id) {
    throw new Error('Nie znaleziono żadnej organizacji na koncie InPost ShipX.');
  }
  cachedOrganizationId = String(items[0].id);
  return cachedOrganizationId;
}

function buildShipmentPayload(order) {
  const { first_name, last_name } = splitFullName(order.buyerName);
  const phone = normalizePolishPhone(order.buyerPhone);
  const email = String(order.buyerEmail || '').trim();

  const receiver = {
    first_name,
    last_name,
    email: email || 'kupujacy@czytella.pl',
    phone: phone || '500000000',
  };

  const parcels = [
    {
      dimensions: {
        length: 19,
        width: 38,
        height: 8,
        unit: 'cm',
      },
      weight: {
        amount: 1,
        unit: 'kg',
      },
    },
  ];

  const basePayload = {
    reference: String(order.id || ''),
    comments: `Czytella zamówienie ${order.id}`,
    parcels,
  };

  if (order.deliveryProvider === 'inpost_paczkomat') {
    const targetPoint = String(order.paczkomatCode || '').trim().toUpperCase();
    if (!targetPoint) {
      throw new Error('Brak kodu Paczkomatu do utworzenia przesyłki InPost.');
    }
    return {
      ...basePayload,
      service: 'inpost_locker_standard',
      receiver,
      custom_attributes: {
        target_point: targetPoint,
        sending_method: 'parcel_locker',
      },
    };
  }

  if (order.deliveryProvider === 'inpost_kurier') {
    receiver.address = parseCourierAddress(order.deliveryAddress, order.buyerPostalCity);
    return {
      ...basePayload,
      service: 'inpost_courier_standard',
      receiver,
    };
  }

  throw new Error(`Nieobsługiwany dostawca InPost: ${order.deliveryProvider}`);
}

function sleep(ms) {
  return new Promise(resolve => setTimeout(resolve, ms));
}

async function createShipmentForOrder(order) {
  const orgId = await resolveOrganizationId();
  const payload = buildShipmentPayload(order);

  const createRes = await shipxFetch(`/v1/organizations/${orgId}/shipments`, {
    method: 'POST',
    body: JSON.stringify(payload),
  });
  let shipment = await createRes.json();

  // ShipX assigns tracking_number asynchronously shortly after creation
  for (let attempt = 0; attempt < 4 && !shipment.tracking_number && shipment.id; attempt++) {
    await sleep(700);
    try {
      const pollRes = await shipxFetch(`/v1/shipments/${shipment.id}`);
      shipment = await pollRes.json();
    } catch (_) {
      break;
    }
  }

  return {
    shipmentId: shipment.id ? String(shipment.id) : null,
    trackingNumber: shipment.tracking_number ? String(shipment.tracking_number) : '',
    status: shipment.status ? String(shipment.status) : 'created',
    raw: shipment,
  };
}

async function fetchShipmentLabelPdf(shipmentId, format = 'A6') {
  const orgId = await resolveOrganizationId();
  const normalizedFormat = String(format || 'A6').toUpperCase() === 'A4' ? 'A4' : 'A6';
  const res = await shipxFetch(`/v1/organizations/${orgId}/shipments/${shipmentId}/label`, {
    headers: {
      Accept: `application/pdf;format=${normalizedFormat}`,
    },
  });
  const arrayBuffer = await res.arrayBuffer();
  return {
    buffer: Buffer.from(arrayBuffer),
    contentType: res.headers.get('content-type') || 'application/pdf',
  };
}

function mapInpostStatusToOrderStatus(inpostStatus) {
  const s = String(inpostStatus || '').toLowerCase();
  if (!s) return null;
  if (s === 'delivered') return 'delivered';
  if (
    s === 'ready_to_pickup' ||
    s === 'ready_to_pickup_from_branch' ||
    s === 'out_for_delivery' ||
    s === 'adopted_at_source_branch' ||
    s === 'sent_from_source_branch' ||
    s === 'adopted_at_sorting_center' ||
    s === 'sent_from_sorting_center' ||
    s === 'adopted_at_target_branch'
  ) {
    return 'in_transit';
  }
  if (s === 'dispatched_by_sender' || s === 'collected_from_sender' || s === 'taken_by_courier') {
    return 'shipped';
  }
  return null;
}

async function fetchShipmentStatus(shipmentId) {
  const res = await shipxFetch(`/v1/shipments/${shipmentId}`);
  const shipment = await res.json();
  return {
    shipmentId: String(shipment.id || shipmentId),
    trackingNumber: shipment.tracking_number ? String(shipment.tracking_number) : '',
    inpostStatus: shipment.status ? String(shipment.status) : '',
    mappedOrderStatus: mapInpostStatusToOrderStatus(shipment.status),
  };
}

async function searchPoints({ query = '', page = 1, perPage = 12 } = {}) {
  const cleanQuery = String(query || '').trim();
  const params = new URLSearchParams({
    type: 'parcel_locker',
    status: 'Operating',
    page: String(page),
    per_page: String(Math.min(Math.max(Number(perPage) || 12, 1), 25)),
  });

  if (cleanQuery) {
    if (/^[A-Z]{2,4}\d{2,4}[A-Z0-9]*$/i.test(cleanQuery)) {
      params.set('name', cleanQuery.toUpperCase());
    } else if (/^\d{2}-\d{3}$/.test(cleanQuery)) {
      params.set('relative_post_code', cleanQuery);
    } else {
      params.set('city', cleanQuery);
    }
  }

  const res = await shipxFetch(`/v1/points?${params.toString()}`);
  const data = await res.json();
  const items = Array.isArray(data.items) ? data.items : [];

  return items.map(pt => {
    const addr = pt.address_details || {};
    const street = addr.street || '';
    const building = addr.building_number || '';
    const postCode = addr.post_code || '';
    const city = addr.city || '';
    const line1 = pt.address?.line1 || [street, building].filter(Boolean).join(' ');
    const line2 = pt.address?.line2 || [postCode, city].filter(Boolean).join(' ');
    return {
      name: pt.name || '',
      city,
      street,
      buildingNumber: building,
      postCode,
      addressLine: [line1, line2].filter(Boolean).join(', '),
      locationDescription: pt.location_description || '',
      openingHours: pt.opening_hours || '24/7',
    };
  });
}

module.exports = {
  isInpostConfigured,
  isInpostProvider,
  getGeowidgetToken,
  getShipxBaseUrl,
  splitFullName,
  normalizePolishPhone,
  parseCourierAddress,
  buildShipmentPayload,
  mapInpostStatusToOrderStatus,
  resolveOrganizationId,
  createShipmentForOrder,
  fetchShipmentLabelPdf,
  fetchShipmentStatus,
  searchPoints,
};
