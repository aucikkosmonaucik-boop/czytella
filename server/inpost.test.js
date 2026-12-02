const test = require('node:test');
const assert = require('node:assert/strict');
const {
  splitFullName,
  normalizePolishPhone,
  parseCourierAddress,
  buildShipmentPayload,
  mapInpostStatusToOrderStatus,
  isInpostProvider,
} = require('./inpost');

test('isInpostProvider identifies InPost delivery providers', () => {
  assert.equal(isInpostProvider('inpost_paczkomat'), true);
  assert.equal(isInpostProvider('inpost_kurier'), true);
  assert.equal(isInpostProvider('dpd'), false);
  assert.equal(isInpostProvider('odbior_osobisty'), false);
});

test('splitFullName splits first and last name cleanly', () => {
  assert.deepEqual(splitFullName('Jan Kowalski'), {
    first_name: 'Jan',
    last_name: 'Kowalski',
  });
  assert.deepEqual(splitFullName('Anna Maria Nowak'), {
    first_name: 'Anna',
    last_name: 'Maria Nowak',
  });
  assert.deepEqual(splitFullName(''), {
    first_name: 'Czytelnik',
    last_name: 'Czytella',
  });
});

test('normalizePolishPhone strips spaces, dashes and +48 prefix', () => {
  assert.equal(normalizePolishPhone('+48 500 100 200'), '500100200');
  assert.equal(normalizePolishPhone('500-100-200'), '500100200');
});

test('parseCourierAddress extracts street, building, flat, postal code and city', () => {
  const addr = parseCourierAddress('ul. Marszałkowska 10/5, 00-001 Warszawa');
  assert.deepEqual(addr, {
    street: 'Marszałkowska',
    building_number: '10',
    flat_number: '5',
    city: 'Warszawa',
    post_code: '00-001',
    country_code: 'PL',
  });
});

test('buildShipmentPayload builds Paczkomat shipment payload', () => {
  const payload = buildShipmentPayload({
    id: 'ord_123',
    deliveryProvider: 'inpost_paczkomat',
    paczkomatCode: 'waw01m',
    buyerName: 'Jan Kowalski',
    buyerEmail: 'jan@example.com',
    buyerPhone: '+48 500 100 200',
  });
  assert.equal(payload.service, 'inpost_locker_standard');
  assert.equal(payload.custom_attributes.target_point, 'WAW01M');
  assert.equal(payload.receiver.phone, '500100200');
  assert.equal(payload.reference, 'ord_123');
});

test('buildShipmentPayload builds Kurier shipment payload', () => {
  const payload = buildShipmentPayload({
    id: 'ord_456',
    deliveryProvider: 'inpost_kurier',
    deliveryAddress: 'Kwiatowa 12, 30-001 Kraków',
    buyerName: 'Anna Nowak',
    buyerEmail: 'anna@example.com',
    buyerPhone: '500300400',
  });
  assert.equal(payload.service, 'inpost_courier_standard');
  assert.equal(payload.receiver.address.street, 'Kwiatowa');
  assert.equal(payload.receiver.address.building_number, '12');
  assert.equal(payload.receiver.address.post_code, '30-001');
  assert.equal(payload.receiver.address.city, 'Kraków');
});

test('mapInpostStatusToOrderStatus maps ShipX statuses to Czytella flow', () => {
  assert.equal(mapInpostStatusToOrderStatus('dispatched_by_sender'), 'shipped');
  assert.equal(mapInpostStatusToOrderStatus('out_for_delivery'), 'in_transit');
  assert.equal(mapInpostStatusToOrderStatus('ready_to_pickup'), 'in_transit');
  assert.equal(mapInpostStatusToOrderStatus('delivered'), 'delivered');
  assert.equal(mapInpostStatusToOrderStatus('confirmed'), null);
});
