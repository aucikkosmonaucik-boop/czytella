const express = require('express');
const cors = require('cors');
const multer = require('multer');
const path = require('path');
const fs = require('fs');
const Jimp = require('jimp');
const { Pool } = require('pg');
require('dotenv').config({ path: path.join(__dirname, '.env') });
require('dotenv').config();
const { moderatePayload, checkImageWithExternalApiIfConfigured } = require('./moderation');
const {
  isInpostConfigured,
  isInpostProvider,
  getGeowidgetToken,
  createShipmentForOrder,
  fetchShipmentLabelPdf,
  fetchShipmentStatus,
  searchPoints,
} = require('./inpost');
const {
  hashPassword,
  verifyPassword,
  generateVerificationCode,
  getVerificationExpiry,
  isValidEmail,
  sendVerificationEmail,
  sendPasswordResetEmail,
  sanitizeUserProfile,
  extractClientIp,
  parseDeviceLabel,
  validatePasswordChangeInput,
} = require('./auth');
const {
  COMMISSION_RECIPIENT_URL,
  calculateOrderCommission,
} = require('./commission');
const {
  validateSellerReviewInput,
  computeSellerRatingStats,
} = require('./reviews');
const {
  MAX_COVER_SIZE_BYTES,
  isFirebaseStorageConfigured,
  validateUploadFile,
  uploadCoverImage,
} = require('./storage');
const {
  isPushConfigured,
  sendPushToTokens,
} = require('./push');
const {
  generateTotpSecret,
  buildOtpAuthUri,
  verifyTotpCode,
  generateTotpQrDataUrl,
} = require('./totp');
const {
  validateAuctionSetup,
  validateBidInput,
  applyBidToListing,
} = require('./auctions');
const {
  buildMerchantFeedXml,
  resolveBaseUrl,
} = require('./merchantFeed');
const {
  buildListingCanonicalUrl,
  buildSitemapXml,
  buildListingJsonLd,
  injectSeoIntoHtml,
} = require('./seo');
const {
  buildReturnPolicyHtml,
} = require('./returnPolicyPage');
const {
  createChatbotRouter,
} = require('./chatbot');
const {
  signAuthToken,
  attachAuth,
  requireAuth,
  requireAdmin,
  isOwnerOrAdmin,
  createRateLimiter,
  securityHeaders,
  buildCorsOptions,
} = require('./security');

const app = express();
const port = process.env.PORT || 8080;

app.disable('x-powered-by');
app.set('trust proxy', 1);

const stripeSecretKey = String(process.env.STRIPE_SECRET_KEY || '').trim();
const stripePublishableKey = String(process.env.STRIPE_PUBLISHABLE_KEY || '').trim();
const stripeWebhookSecret = String(process.env.STRIPE_WEBHOOK_SECRET || '').trim();
const stripe = stripeSecretKey ? require('stripe')(stripeSecretKey) : null;
const appBaseUrl = String(process.env.APP_BASE_URL || 'https://czytella.vercel.app').replace(/\/$/, '');

const authRateLimiter = createRateLimiter({
  windowMs: 15 * 60 * 1000,
  max: 25,
  keyPrefix: 'auth',
  message: 'Zbyt wiele prób logowania lub weryfikacji. Spróbuj ponownie za kilka minut.',
});

const accountSecurityRateLimiter = createRateLimiter({
  windowMs: 15 * 60 * 1000,
  max: 15,
  keyPrefix: 'acct-sec',
  message: 'Zbyt wiele operacji bezpieczeństwa konta. Spróbuj ponownie za chwilę.',
});

const writeApiRateLimiter = createRateLimiter({
  windowMs: 60 * 1000,
  max: 120,
  keyPrefix: 'api-write',
  message: 'Zbyt wiele żądań w krótkim czasie. Zwolnij na chwilę.',
});

app.use(securityHeaders);
app.use(cors(buildCorsOptions({ appBaseUrl })));
app.use(attachAuth);

// Stripe Webhook must receive raw body BEFORE express.json()
app.post('/api/payments/webhook', express.raw({ type: 'application/json' }), async (req, res) => {
  if (!stripe) {
    return res.status(503).json({ error: 'Stripe nie jest skonfigurowany na serwerze.' });
  }
  let event;
  try {
    if (stripeWebhookSecret) {
      const sig = req.headers['stripe-signature'];
      event = stripe.webhooks.constructEvent(req.body, sig, stripeWebhookSecret);
    } else {
      event = JSON.parse(req.body.toString('utf8'));
    }
  } catch (err) {
    console.error('Stripe webhook signature error:', err.message);
    return res.status(400).send(`Webhook Error: ${err.message}`);
  }

  try {
    if (event.type === 'checkout.session.completed') {
      const session = event.data.object;
      const orderId = session?.metadata?.orderId;
      const paymentIntentId = typeof session?.payment_intent === 'string'
        ? session.payment_intent
        : session?.payment_intent?.id || null;

      if (orderId) {
        if (pool) {
          await pool.query(
            `UPDATE orders SET
               status = CASE WHEN status = 'awaiting_payment' THEN 'paid' ELSE status END,
               payment_status = 'paid',
               stripe_payment_intent_id = COALESCE($1, stripe_payment_intent_id),
               updated_at = NOW()
             WHERE id = $2`,
            [paymentIntentId, orderId]
          );
        } else {
          const ord = inMemoryOrders.find(o => o.id === orderId);
          if (ord) {
            if (ord.status === 'awaiting_payment') ord.status = 'paid';
            ord.paymentStatus = 'paid';
            if (paymentIntentId) ord.stripePaymentIntentId = paymentIntentId;
            ord.updatedAt = new Date().toISOString();
          }
        }

        const order = await findOrderById(orderId);
        if (order) {
          // Mark purchased listings as sold only after Stripe confirms payment
          for (const it of (order.items || [])) {
            if (!it.listingId) continue;
            if (pool) {
              await pool.query('UPDATE listings SET is_sold = true WHERE id = $1', [it.listingId]);
            } else {
              const idx = inMemoryListings.findIndex(l => l.id === it.listingId);
              if (idx !== -1) inMemoryListings[idx].isSold = true;
            }
          }
          const titlesSummary = (order.items || []).map(i => `„${i.title}”`).join(', ');
          await createSystemNotification({
            targetEmail: order.buyerEmail,
            title: `💳 Płatność potwierdzona – ${order.deliveryProviderName}`,
            message: `Płatność za ${titlesSummary} (${Number(order.totalAmount).toFixed(2)} zł) została zaksięgowana przez Stripe. Numer przesyłki: ${order.trackingNumber}.`,
            type: 'success',
          });
          const sellerEmails = await resolveSellerEmailsForOrder(order);
          for (const sEmail of sellerEmails) {
            await createSystemNotification({
              targetEmail: sEmail,
              title: '💰 Opłacone zamówienie! Wygeneruj etykietę',
              message: `Kupujący ${order.buyerName} opłacił zamówienie (${titlesSummary}). Otwórz Panel Sprzedawcy, wygeneruj etykietę (${order.trackingNumber}) i nadaj paczkę.`,
              type: 'success',
            });
          }
        }
      }
    } else if (event.type === 'account.updated') {
      const account = event.data.object;
      if (account?.id) {
        const completed = Boolean(account.charges_enabled && account.payouts_enabled);
        if (pool) {
          await pool.query(
            `UPDATE users SET
               stripe_onboarding_completed = $1,
               raw_json = jsonb_set(
                 jsonb_set(COALESCE(raw_json, '{}'::jsonb), '{stripeOnboardingCompleted}', to_jsonb($1::boolean)),
                 '{payoutIdentityVerified}', to_jsonb($1::boolean)
               ),
               updated_at = NOW()
             WHERE stripe_account_id = $2`,
            [completed, account.id]
          );
        }
      }
    }
    return res.json({ received: true });
  } catch (err) {
    console.error('Stripe webhook handling error:', err.message);
    return res.status(500).json({ error: 'Webhook processing failed' });
  }
});

app.use(express.json());

// ── Database Connection ────────────────────────────────────────────────────────
const databaseUrl = process.env.DATABASE_URL;
let pool = null;

if (databaseUrl) {
  pool = new Pool({
    connectionString: databaseUrl,
    ssl: databaseUrl.includes('railway') || databaseUrl.includes('localhost')
      ? false
      : { rejectUnauthorized: false }
  });

  // Test connection on startup
  pool.connect()
    .then(client => {
      console.log('✅ Connected to PostgreSQL database successfully!');
      client.release();
      initTables();
    })
    .catch(err => {
      console.error('❌ Failed to connect to PostgreSQL:', err.message);
    });
} else {
  console.warn('⚠️ No DATABASE_URL provided. Server running in in-memory fallback mode.');
}

// In-memory fallback if no DB connected
let inMemoryListings = [];
let inMemoryUsers = {};
let inMemoryConversations = [];
let inMemoryMessages = [];
let inMemoryNotifications = [];
let inMemoryNotificationReads = {};
let inMemoryOrders = [];
let inMemorySellerReviews = [];
let inMemorySellerFollows = [];
let inMemoryLoginHistory = [];
let inMemoryBookDiscussions = [];
let inMemoryAbuseReports = [];
let inMemoryAuctionBids = [];
const inMemoryDeviceTokens = new Map();

const SUPER_ADMIN_EMAILS = new Set([
  'aucikkosmonaucik@gmail.com',
  'admin@czytella.pl',
]);

function checkIsSuperAdminEmail(email) {
  return SUPER_ADMIN_EMAILS.has(String(email || '').trim().toLowerCase());
}

function seedDefaultAdminInMemory() {
  const adminEmail = 'admin@czytella.pl';
  const existing = inMemoryUsers[adminEmail];
  inMemoryUsers[adminEmail] = {
    id: existing?.id || 'user_admin_czytella',
    email: adminEmail,
    name: existing?.name || 'Administrator Czytella',
    city: existing?.city || 'Warszawa',
    bio: existing?.bio || 'Konto administratora platformy Czytella',
    avatarUrl: existing?.avatarUrl || null,
    rating: 5.0,
    completedExchanges: existing?.completedExchanges || 0,
    isAdmin: true,
    isBlocked: false,
    isVerified: true,
    passwordHash: hashPassword('Oraetlabora1989!'),
    createdAt: existing?.createdAt || new Date().toISOString(),
  };
}
seedDefaultAdminInMemory();

async function initTables() {
  if (!pool) return;
  const sql = `
    CREATE TABLE IF NOT EXISTS listings (
      id VARCHAR(64) PRIMARY KEY,
      title VARCHAR(255) NOT NULL,
      author VARCHAR(255) NOT NULL,
      isbn VARCHAR(32),
      cover_url TEXT,
      category VARCHAR(100),
      condition VARCHAR(50),
      seller_id VARCHAR(64) NOT NULL,
      seller_name VARCHAR(120) NOT NULL,
      seller_rating NUMERIC(3, 1) DEFAULT 4.9,
      completed_exchanges_count INT DEFAULT 0,
      city VARCHAR(100) NOT NULL,
      district VARCHAR(100),
      latitude NUMERIC(10, 6) NOT NULL,
      longitude NUMERIC(10, 6) NOT NULL,
      type VARCHAR(20) NOT NULL DEFAULT 'both',
      price NUMERIC(10, 2),
      exchange_preferences TEXT,
      raw_json JSONB,
      created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
    );

    CREATE TABLE IF NOT EXISTS conversations (
      id VARCHAR(128) PRIMARY KEY,
      listing_id VARCHAR(64) NOT NULL,
      book_title VARCHAR(255) NOT NULL,
      book_author VARCHAR(255) NOT NULL,
      book_cover_url TEXT,
      buyer_id VARCHAR(64) NOT NULL,
      buyer_name VARCHAR(120) NOT NULL,
      buyer_city VARCHAR(100) DEFAULT 'Warszawa',
      seller_id VARCHAR(64) NOT NULL,
      seller_name VARCHAR(120) NOT NULL,
      seller_city VARCHAR(100) DEFAULT 'Warszawa',
      updated_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
      created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
    );

    CREATE TABLE IF NOT EXISTS messages (
      id VARCHAR(64) PRIMARY KEY,
      conversation_id VARCHAR(128) NOT NULL,
      sender_id VARCHAR(64) NOT NULL,
      sender_name VARCHAR(120) NOT NULL,
      text TEXT,
      is_me BOOLEAN DEFAULT false,
      proposal_data JSONB,
      read_at TIMESTAMP WITH TIME ZONE,
      created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
    );

    CREATE TABLE IF NOT EXISTS users (
      id VARCHAR(64) PRIMARY KEY,
      email VARCHAR(180) UNIQUE NOT NULL,
      name VARCHAR(120) NOT NULL,
      city VARCHAR(100) NOT NULL DEFAULT 'Warszawa',
      bio TEXT,
      avatar_url TEXT,
      rating NUMERIC(3, 1) DEFAULT 5.0,
      completed_exchanges INT DEFAULT 0,
      raw_json JSONB,
      created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
      updated_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
    );

    CREATE TABLE IF NOT EXISTS listing_favorites (
      listing_id VARCHAR(64) NOT NULL,
      user_id VARCHAR(64) NOT NULL,
      created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
      PRIMARY KEY (listing_id, user_id)
    );

    CREATE TABLE IF NOT EXISTS notifications (
      id VARCHAR(64) PRIMARY KEY,
      target_email VARCHAR(180),
      title VARCHAR(200) NOT NULL,
      message TEXT NOT NULL,
      type VARCHAR(32) NOT NULL DEFAULT 'info',
      sender_email VARCHAR(180),
      created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
    );

    CREATE TABLE IF NOT EXISTS notification_reads (
      notification_id VARCHAR(64) NOT NULL,
      user_email VARCHAR(180) NOT NULL,
      read_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
      PRIMARY KEY (notification_id, user_email)
    );

    CREATE TABLE IF NOT EXISTS device_tokens (
      token TEXT PRIMARY KEY,
      user_email VARCHAR(180) NOT NULL,
      platform VARCHAR(20) NOT NULL DEFAULT 'android',
      updated_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
    );
    CREATE INDEX IF NOT EXISTS idx_device_tokens_email
      ON device_tokens (LOWER(user_email));

    CREATE TABLE IF NOT EXISTS orders (
      id VARCHAR(64) PRIMARY KEY,
      buyer_id VARCHAR(64) NOT NULL,
      buyer_email VARCHAR(180) NOT NULL,
      buyer_name VARCHAR(120) NOT NULL,
      delivery_provider VARCHAR(64) NOT NULL,
      delivery_provider_name VARCHAR(120) NOT NULL,
      delivery_cost NUMERIC(10, 2) NOT NULL DEFAULT 0,
      delivery_address TEXT,
      paczkomat_code VARCHAR(64),
      items_json JSONB NOT NULL,
      items_total NUMERIC(10, 2) NOT NULL DEFAULT 0,
      total_amount NUMERIC(10, 2) NOT NULL DEFAULT 0,
      status VARCHAR(32) NOT NULL DEFAULT 'paid',
      tracking_number VARCHAR(64) NOT NULL,
      created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
      updated_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
    );

    CREATE TABLE IF NOT EXISTS seller_reviews (
      id VARCHAR(64) PRIMARY KEY,
      seller_id VARCHAR(64) NOT NULL,
      reviewer_id VARCHAR(64) NOT NULL,
      reviewer_name VARCHAR(120) NOT NULL,
      reviewer_email VARCHAR(180) NOT NULL,
      rating INT NOT NULL CHECK (rating >= 1 AND rating <= 5),
      comment TEXT NOT NULL DEFAULT '',
      listing_id VARCHAR(64),
      created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
      updated_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
      UNIQUE (seller_id, reviewer_id)
    );

    CREATE TABLE IF NOT EXISTS seller_follows (
      follower_id VARCHAR(64) NOT NULL,
      follower_email VARCHAR(180) NOT NULL,
      seller_id VARCHAR(64) NOT NULL,
      seller_name VARCHAR(120) NOT NULL DEFAULT '',
      created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
      PRIMARY KEY (follower_id, seller_id)
    );
    CREATE INDEX IF NOT EXISTS idx_seller_follows_seller_id ON seller_follows (seller_id);

    CREATE TABLE IF NOT EXISTS login_history (
      id VARCHAR(64) PRIMARY KEY,
      user_id VARCHAR(64) NOT NULL,
      user_email VARCHAR(180) NOT NULL,
      ip_address VARCHAR(120),
      user_agent TEXT,
      device_label VARCHAR(160),
      status VARCHAR(32) NOT NULL DEFAULT 'success',
      created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
    );
    CREATE INDEX IF NOT EXISTS idx_login_history_email_created ON login_history (LOWER(user_email), created_at DESC);

    CREATE TABLE IF NOT EXISTS book_discussions (
      id VARCHAR(64) PRIMARY KEY,
      book_key VARCHAR(255) NOT NULL,
      book_title VARCHAR(300) NOT NULL,
      book_author VARCHAR(240) NOT NULL DEFAULT '',
      book_isbn VARCHAR(64) NOT NULL DEFAULT '',
      book_cover_url TEXT,
      user_id VARCHAR(64) NOT NULL,
      user_name VARCHAR(120) NOT NULL,
      user_email VARCHAR(180) NOT NULL DEFAULT '',
      comment TEXT NOT NULL,
      parent_id VARCHAR(64),
      liked_by_json JSONB NOT NULL DEFAULT '[]'::jsonb,
      created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
      updated_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
    );
    CREATE INDEX IF NOT EXISTS idx_book_discussions_key_created ON book_discussions (book_key, created_at DESC);
    CREATE INDEX IF NOT EXISTS idx_book_discussions_user_id ON book_discussions (user_id);

    CREATE TABLE IF NOT EXISTS abuse_reports (
      id VARCHAR(64) PRIMARY KEY,
      target_type VARCHAR(32) NOT NULL,
      target_id VARCHAR(120) NOT NULL DEFAULT '',
      target_label VARCHAR(300) NOT NULL DEFAULT '',
      reported_user_id VARCHAR(64) NOT NULL DEFAULT '',
      reported_user_name VARCHAR(120) NOT NULL DEFAULT '',
      reported_user_email VARCHAR(180) NOT NULL DEFAULT '',
      reporter_id VARCHAR(64) NOT NULL,
      reporter_name VARCHAR(120) NOT NULL,
      reporter_email VARCHAR(180) NOT NULL DEFAULT '',
      category VARCHAR(64) NOT NULL,
      description TEXT NOT NULL,
      status VARCHAR(32) NOT NULL DEFAULT 'pending',
      admin_note TEXT NOT NULL DEFAULT '',
      resolved_by VARCHAR(180) NOT NULL DEFAULT '',
      created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
      updated_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
    );
    CREATE INDEX IF NOT EXISTS idx_abuse_reports_status_created ON abuse_reports (status, created_at DESC);

    CREATE TABLE IF NOT EXISTS auction_bids (
      id VARCHAR(64) PRIMARY KEY,
      listing_id VARCHAR(64) NOT NULL,
      bidder_id VARCHAR(64) NOT NULL,
      bidder_name VARCHAR(120) NOT NULL,
      amount NUMERIC(10, 2) NOT NULL,
      created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
    );
    CREATE INDEX IF NOT EXISTS idx_auction_bids_listing_amount ON auction_bids (listing_id, amount DESC, created_at DESC);
  `;
  try {
    await pool.query(sql);
    console.log('✅ Database tables initialized (listings, messages, listing_favorites, notifications).');

    // Schema updates for users & listings tables
    try {
      await pool.query(`
        ALTER TABLE users ADD COLUMN IF NOT EXISTS is_blocked BOOLEAN DEFAULT false;
        ALTER TABLE users ADD COLUMN IF NOT EXISTS is_admin BOOLEAN DEFAULT false;
        ALTER TABLE users ADD COLUMN IF NOT EXISTS password_hash TEXT;
        ALTER TABLE users ADD COLUMN IF NOT EXISTS is_verified BOOLEAN DEFAULT false;
        ALTER TABLE users ADD COLUMN IF NOT EXISTS verification_code VARCHAR(16);
        ALTER TABLE users ADD COLUMN IF NOT EXISTS verification_expires_at TIMESTAMP WITH TIME ZONE;
        ALTER TABLE users ADD COLUMN IF NOT EXISTS stripe_account_id VARCHAR(120);
        ALTER TABLE users ADD COLUMN IF NOT EXISTS stripe_onboarding_completed BOOLEAN DEFAULT false;
        ALTER TABLE users ADD COLUMN IF NOT EXISTS two_factor_enabled BOOLEAN DEFAULT false;
        ALTER TABLE users ADD COLUMN IF NOT EXISTS two_factor_secret TEXT;
        ALTER TABLE users ADD COLUMN IF NOT EXISTS two_factor_pending_secret TEXT;
        ALTER TABLE listings ADD COLUMN IF NOT EXISTS views_count INT DEFAULT 0;
        ALTER TABLE messages ADD COLUMN IF NOT EXISTS read_at TIMESTAMP WITH TIME ZONE;
        ALTER TABLE listings ADD COLUMN IF NOT EXISTS is_sold BOOLEAN DEFAULT false;
        ALTER TABLE orders ADD COLUMN IF NOT EXISTS buyer_phone VARCHAR(40);
        ALTER TABLE orders ADD COLUMN IF NOT EXISTS buyer_postal_city VARCHAR(120);
        ALTER TABLE orders ADD COLUMN IF NOT EXISTS payment_method VARCHAR(64);
        ALTER TABLE orders ADD COLUMN IF NOT EXISTS payment_status VARCHAR(32) DEFAULT 'paid';
        ALTER TABLE orders ADD COLUMN IF NOT EXISTS settlement_status VARCHAR(32) DEFAULT 'pending';
        ALTER TABLE orders ADD COLUMN IF NOT EXISTS platform_fee NUMERIC(10, 2) DEFAULT 0;
        ALTER TABLE orders ADD COLUMN IF NOT EXISTS seller_payout NUMERIC(10, 2) DEFAULT 0;
        ALTER TABLE notifications ADD COLUMN IF NOT EXISTS listing_id VARCHAR(64);
        ALTER TABLE orders ADD COLUMN IF NOT EXISTS label_generated BOOLEAN DEFAULT false;
        ALTER TABLE orders ADD COLUMN IF NOT EXISTS label_generated_at TIMESTAMP WITH TIME ZONE;
        ALTER TABLE orders ADD COLUMN IF NOT EXISTS buyer_confirmed_at TIMESTAMP WITH TIME ZONE;
        ALTER TABLE orders ADD COLUMN IF NOT EXISTS issue_status VARCHAR(32);
        ALTER TABLE orders ADD COLUMN IF NOT EXISTS issue_reason VARCHAR(160);
        ALTER TABLE orders ADD COLUMN IF NOT EXISTS issue_description TEXT;
        ALTER TABLE orders ADD COLUMN IF NOT EXISTS issue_created_at TIMESTAMP WITH TIME ZONE;
        ALTER TABLE orders ADD COLUMN IF NOT EXISTS return_status VARCHAR(32);
        ALTER TABLE orders ADD COLUMN IF NOT EXISTS return_type VARCHAR(32);
        ALTER TABLE orders ADD COLUMN IF NOT EXISTS return_reason VARCHAR(160);
        ALTER TABLE orders ADD COLUMN IF NOT EXISTS return_description TEXT;
        ALTER TABLE orders ADD COLUMN IF NOT EXISTS return_resolution_note TEXT;
        ALTER TABLE orders ADD COLUMN IF NOT EXISTS return_created_at TIMESTAMP WITH TIME ZONE;
        ALTER TABLE orders ADD COLUMN IF NOT EXISTS return_updated_at TIMESTAMP WITH TIME ZONE;
        ALTER TABLE orders ADD COLUMN IF NOT EXISTS stripe_session_id VARCHAR(180);
        ALTER TABLE orders ADD COLUMN IF NOT EXISTS stripe_payment_intent_id VARCHAR(180);
        ALTER TABLE orders ADD COLUMN IF NOT EXISTS stripe_transfer_id VARCHAR(180);
        ALTER TABLE orders ADD COLUMN IF NOT EXISTS stripe_refund_id VARCHAR(180);
        ALTER TABLE orders ADD COLUMN IF NOT EXISTS inpost_shipment_id VARCHAR(64);
        ALTER TABLE orders ADD COLUMN IF NOT EXISTS seller_order_cleared BOOLEAN DEFAULT false;
        ALTER TABLE orders ADD COLUMN IF NOT EXISTS seller_dispute_cleared BOOLEAN DEFAULT false;
        ALTER TABLE orders ADD COLUMN IF NOT EXISTS seller_settlement_cleared BOOLEAN DEFAULT false;
        UPDATE users SET is_admin = true, is_verified = true WHERE LOWER(email) IN ('aucikkosmonaucik@gmail.com', 'admin@czytella.pl');
      `);

      const adminPasswordHash = hashPassword('Oraetlabora1989!');
      const adminProfileJson = {
        id: 'user_admin_czytella',
        email: 'admin@czytella.pl',
        name: 'Administrator Czytella',
        city: 'Warszawa',
        bio: 'Konto administratora platformy Czytella',
        rating: 5.0,
        completedExchanges: 0,
        isAdmin: true,
        isBlocked: false,
        isVerified: true,
        createdAt: new Date().toISOString(),
      };
      await pool.query(
        `INSERT INTO users (
           id, email, name, city, bio, rating, completed_exchanges,
           is_admin, is_blocked, is_verified, password_hash, raw_json
         ) VALUES ($1, $2, $3, $4, $5, 5.0, 0, true, false, true, $6, $7)
         ON CONFLICT (email) DO UPDATE SET
           is_admin = true,
           is_blocked = false,
           is_verified = true,
           password_hash = EXCLUDED.password_hash,
           updated_at = NOW()`,
        [
          'user_admin_czytella',
          'admin@czytella.pl',
          'Administrator Czytella',
          'Warszawa',
          'Konto administratora platformy Czytella',
          adminPasswordHash,
          JSON.stringify(adminProfileJson),
        ]
      );
      console.log('✅ Admin, auth, blocking, and views_count columns initialized.');
    } catch (colErr) {
      console.warn('Schema column note:', colErr.message);
    }

    // Harmonize listings raw_json with column values for seller_name, city, and seller_id
    try {
      await pool.query(`
        UPDATE listings
        SET raw_json = jsonb_set(
          jsonb_set(
            jsonb_set(raw_json, '{sellerName}', to_jsonb(seller_name::text)),
            '{city}', to_jsonb(city::text)
          ),
          '{sellerId}', to_jsonb(seller_id::text)
        )
        WHERE raw_json IS NOT NULL
          AND (
            (raw_json->>'sellerName') IS DISTINCT FROM seller_name
            OR (raw_json->>'city') IS DISTINCT FROM city
            OR (raw_json->>'sellerId') IS DISTINCT FROM seller_id
          );
      `);
      console.log('✅ Synchronized listings raw_json with column values.');
    } catch (syncErr) {
      console.warn('Listing column sync note:', syncErr.message);
    }
  } catch (err) {
    console.error('❌ Error initializing tables:', err.message);
  }
}

// ── Healthcheck & DB Status Endpoints ───────────────────────────────────────────
app.get('/healthz', (req, res) => {
  res.status(200).send('healthy\n');
});

app.get('/api/db-check', async (req, res) => {
  if (!pool) {
    return res.status(503).json({
      status: 'error',
      connected: false,
      message: 'Brak zmiennej DATABASE_URL w konfiguracji środowiska.',
      hint: 'W panelu Railway dodaj Reference Variable -> DATABASE_URL z serwisu PostgreSQL.'
    });
  }

  try {
    const result = await pool.query(`
      SELECT 
        NOW() as server_time,
        current_database() as database_name,
        version() as pg_version,
        (SELECT COUNT(*) FROM listings) as listings_count
    `);
    const row = result.rows[0];
    res.json({
      status: 'success',
      connected: true,
      database: row.database_name,
      serverTime: row.server_time,
      postgresVersion: row.pg_version.split(' on ')[0],
      totalListingsInDb: parseInt(row.listings_count, 10),
      message: '🎉 Połączenie z bazą PostgreSQL na Railway działa prawidłowo!'
    });
  } catch (err) {
    res.status(500).json({
      status: 'error',
      connected: false,
      error: err.message,
      hint: 'Upewnij się, że serwis PostgreSQL na Railway jest aktywny i połączony.'
    });
  }
});

// ── Listings API ───────────────────────────────────────────────────────────────

// Helper to look up a listing by ID from PostgreSQL or in-memory
async function findListingById(listingId) {
  if (!listingId) return null;
  const cleanId = String(listingId).trim();

  if (pool) {
    try {
      const { rows } = await pool.query(
        `SELECT l.*, u.avatar_url AS seller_avatar_url
         FROM listings l
         LEFT JOIN users u ON u.id = l.seller_id
         WHERE l.id = $1 LIMIT 1`,
        [cleanId]
      );
      if (rows.length > 0) {
        const row = rows[0];
        const raw = row.raw_json || {};
        if (row.seller_avatar_url) {
          raw.sellerAvatarUrl = row.seller_avatar_url;
        }
        return {
          id: row.id,
          title: raw.book?.title || row.title || 'Książka',
          author: raw.book?.author || row.author || 'Autor nieznany',
          isbn: raw.book?.isbn || row.isbn || '',
          coverUrl: raw.book?.coverUrl || row.cover_url || null,
          category: raw.book?.category || row.category || '',
          condition: raw.book?.condition || row.condition || 'veryGood',
          description: raw.book?.description || '',
          sellerId: row.seller_id || raw.sellerId || '',
          sellerName: raw.sellerName || row.seller_name || 'Użytkownik Czytella',
          sellerRating: raw.sellerRating || Number(row.seller_rating) || 4.9,
          completedExchangesCount: raw.completedExchangesCount || row.completed_exchanges_count || 0,
          city: raw.city || row.city || 'Warszawa',
          district: raw.district || row.district || null,
          type: raw.type || row.type || 'both',
          price: raw.price != null ? raw.price : (row.price != null ? Number(row.price) : null),
          exchangePreferences: raw.exchangePreferences || row.exchange_preferences || '',
          rawJson: row.raw_json || null
        };
      }
    } catch (err) {
      console.error('Error fetching listing from DB for OG tags:', err.message);
    }
  }

  const mem = inMemoryListings.find(l => l.id === cleanId);
  if (mem) {
    return {
      id: mem.id,
      title: mem.book?.title || 'Książka',
      author: mem.book?.author || 'Nieznany',
      isbn: mem.book?.isbn || '',
      coverUrl: mem.book?.coverUrl || null,
      category: mem.book?.category || '',
      condition: mem.book?.condition || 'veryGood',
      description: mem.book?.description || '',
      sellerId: mem.sellerId || '',
      sellerName: mem.sellerName || 'Użytkownik Czytella',
      sellerRating: mem.sellerRating || 4.9,
      completedExchangesCount: mem.completedExchangesCount || 0,
      city: mem.city || 'Warszawa',
      district: mem.district || null,
      type: mem.type || 'both',
      price: mem.price != null ? mem.price : null,
      exchangePreferences: mem.exchangePreferences || '',
      rawJson: mem
    };
  }

  return null;
}

// GET /api/listings
app.get('/api/listings', async (req, res) => {
  const userId = (req.query.userId || '').toString().trim();
  if (pool) {
    try {
      const { rows } = await pool.query(
        `SELECT l.raw_json, l.seller_name, l.city, l.seller_id,
                u.avatar_url AS seller_avatar_url,
                COALESCE(l.views_count, 0)::int AS views_count,
                COALESCE(f.fav_count, 0)::int AS favorites_count,
                COALESCE(uf.is_fav, false) AS is_favorited
         FROM listings l
         LEFT JOIN users u ON u.id = l.seller_id
         LEFT JOIN (
           SELECT listing_id, COUNT(*)::int AS fav_count
           FROM listing_favorites
           GROUP BY listing_id
         ) f ON f.listing_id = l.id
         LEFT JOIN (
           SELECT listing_id, true AS is_fav
           FROM listing_favorites
           WHERE user_id = $1
         ) uf ON uf.listing_id = l.id
         WHERE COALESCE(l.is_sold, false) = false
         ORDER BY l.created_at DESC`,
        [userId]
      );
      const listings = rows.map(r => {
        const raw = r.raw_json;
        if (!raw) return null;
        if (r.seller_name && raw.sellerName !== r.seller_name) {
          raw.sellerName = r.seller_name;
        }
        if (r.city && raw.city !== r.city) {
          raw.city = r.city;
        }
        if (r.seller_id && raw.sellerId !== r.seller_id) {
          raw.sellerId = r.seller_id;
        }
        if (r.seller_avatar_url) {
          raw.sellerAvatarUrl = r.seller_avatar_url;
        }
        raw.viewsCount = Number(r.views_count || 0);
        raw.favoritesCount = Number(r.favorites_count || 0);
        raw.isFavorited = Boolean(r.is_favorited);
        return raw;
      }).filter(Boolean);
      return res.json(listings);
    } catch (err) {
      console.error('Error fetching listings from DB:', err.message);
      return res.status(500).json({ error: 'Failed to fetch listings' });
    }
  }
  res.json(inMemoryListings.filter(l => !l.isSold));
});

// GET /feed.xml and /api/feed.xml (Google Merchant Center RSS 2.0 XML product feed)
app.get(['/feed.xml', '/api/feed.xml'], async (req, res) => {
  try {
    let listings = [];
    if (pool) {
      const { rows } = await pool.query(
        `SELECT l.raw_json, l.id, l.title, l.author, l.isbn, l.cover_url,
                l.category, l.condition, l.city, l.type, l.price, l.is_sold
         FROM listings l
         WHERE COALESCE(l.is_sold, false) = false
           AND l.price IS NOT NULL
           AND l.price > 0
         ORDER BY l.created_at DESC`
      );
      listings = rows.map((r) => {
        const raw = r.raw_json || {};
        return {
          ...raw,
          id: raw.id || r.id,
          city: raw.city || r.city,
          type: raw.type || r.type,
          price: raw.price != null ? raw.price : Number(r.price),
          isSold: Boolean(r.is_sold || raw.isSold),
          book: {
            ...(raw.book || {}),
            title: raw.book?.title || r.title,
            author: raw.book?.author || r.author,
            isbn: raw.book?.isbn || r.isbn,
            coverUrl: raw.book?.coverUrl || r.cover_url,
            category: raw.book?.category || r.category,
            condition: raw.book?.condition || r.condition,
          },
        };
      });
    } else {
      listings = inMemoryListings.filter((l) => !l.isSold);
    }

    const baseUrl = resolveBaseUrl(req, appBaseUrl || 'https://czytella.pl');
    const xml = buildMerchantFeedXml(listings, { baseUrl });
    res.setHeader('Content-Type', 'application/xml; charset=utf-8');
    res.setHeader('Cache-Control', 'public, max-age=900');
    return res.status(200).send(xml);
  } catch (err) {
    console.error('Error generating Merchant Center feed:', err.message);
    return res.status(500).type('text/plain').send('Failed to generate product feed');
  }
});

// GET /zasady-zwrotow (public crawlable return policy page for Google Merchant Center)
app.get(['/zasady-zwrotow', '/zasady-zwrot%C3%B3w'], (req, res) => {
  const baseUrl = resolveBaseUrl(req, appBaseUrl || 'https://czytella.pl');
  const html = buildReturnPolicyHtml({ baseUrl, contactEmail: 'konrad.grabarek@yahoo.com' });
  res.setHeader('Content-Type', 'text/html; charset=utf-8');
  res.setHeader('Cache-Control', 'public, max-age=3600');
  return res.status(200).send(html);
});

// GET /api/listings/:id
app.get('/api/listings/:id', async (req, res) => {
  const listing = await findListingById(req.params.id);
  if (listing) {
    if (listing.rawJson) {
      return res.json(listing.rawJson);
    }
    return res.json({
      id: listing.id,
      book: {
        id: listing.id,
        isbn: listing.isbn,
        title: listing.title,
        author: listing.author,
        description: listing.description,
        coverUrl: listing.coverUrl,
        category: listing.category,
        condition: listing.condition,
      },
      sellerId: 'unknown',
      sellerName: listing.sellerName,
      sellerRating: listing.sellerRating,
      completedExchangesCount: listing.completedExchangesCount,
      city: listing.city,
      district: listing.district,
      latitude: 52.2297,
      longitude: 21.0122,
      type: listing.type,
      price: listing.price,
      exchangePreferences: listing.exchangePreferences,
      createdAt: new Date().toISOString(),
      isUserListing: false,
    });
  }
  res.status(404).json({ error: 'Listing not found' });
});

// GET /api/listings/:id/cover
app.get('/api/listings/:id/cover', async (req, res) => {
  try {
    const listing = await findListingById(req.params.id);
    if (!listing || !listing.coverUrl) {
      return res.redirect('/icons/og-image.png');
    }

    const coverUrl = listing.coverUrl.trim();
    if (coverUrl.startsWith('data:image/')) {
      const matches = coverUrl.match(/^data:([a-zA-Z0-9]+\/[a-zA-Z0-9-.+]+);base64,(.+)$/);
      if (matches && matches[1] && matches[2]) {
        const mimeType = matches[1];
        const buffer = Buffer.from(matches[2], 'base64');
        res.setHeader('Content-Type', mimeType);
        res.setHeader('Cache-Control', 'public, max-age=86400');
        return res.send(buffer);
      }
    }

    if (coverUrl.startsWith('http://') || coverUrl.startsWith('https://')) {
      return res.redirect(coverUrl);
    }

    return res.redirect('/icons/og-image.png');
  } catch (err) {
    console.error('Error serving cover image:', err.message);
    return res.redirect('/icons/og-image.png');
  }
});

// GET /api/listings/:id/og-image
// Renders a 1200x630 landscape preview with the FULL book cover centered (no cropping)
app.get('/api/listings/:id/og-image', async (req, res) => {
  try {
    const listing = await findListingById(req.params.id);
    if (!listing || !listing.coverUrl) {
      return res.redirect('/icons/og-image.png');
    }

    const rawCover = listing.coverUrl.trim();
    let coverBuffer = null;

    if (rawCover.startsWith('data:image/')) {
      const matches = rawCover.match(/^data:([a-zA-Z0-9]+\/[a-zA-Z0-9-.+]+);base64,(.+)$/);
      if (matches && matches[2]) {
        coverBuffer = Buffer.from(matches[2], 'base64');
      }
    } else {
      let fetchUrl = rawCover;
      if (fetchUrl.startsWith('//')) {
        fetchUrl = 'https:' + fetchUrl;
      }
      if (fetchUrl.startsWith('http://') || fetchUrl.startsWith('https://')) {
        const resp = await fetch(fetchUrl, {
          signal: AbortSignal.timeout(5000),
          headers: { 'User-Agent': 'CzytellaBot/1.0' }
        });
        if (resp.ok) {
          coverBuffer = Buffer.from(await resp.arrayBuffer());
        }
      }
    }

    if (!coverBuffer || coverBuffer.length === 0) {
      return res.redirect(`/api/listings/${encodeURIComponent(req.params.id)}/cover`);
    }

    const coverImg = await Jimp.read(coverBuffer);
    coverImg.scaleToFit(1120, 570);

    const canvas = await new Jimp(1200, 630, 0x111612FF);
    const x = Math.round((1200 - coverImg.bitmap.width) / 2);
    const y = Math.round((630 - coverImg.bitmap.height) / 2);
    canvas.composite(coverImg, x, y);

    const outBuffer = await canvas.quality(88).getBufferAsync(Jimp.MIME_JPEG);
    res.setHeader('Content-Type', 'image/jpeg');
    res.setHeader('Cache-Control', 'public, max-age=86400');
    return res.send(outBuffer);
  } catch (err) {
    console.error('Error generating OG cover image:', err.message);
    return res.redirect(`/api/listings/${encodeURIComponent(req.params.id)}/cover`);
  }
});

// ── ISBN Lookup & Cover Proxy (for APK, Android browser & Web) ─────────────────
const isbnLookupCache = new Map();

function normalizeIsbnServer(raw) {
  return String(raw || '').replace(/[^0-9Xx]/g, '').toUpperCase();
}

function cleanBnTitleServer(rawTitle) {
  let title = String(rawTitle || '').trim();
  if (title.includes(' / ')) {
    title = title.split(' / ')[0].trim();
  }
  title = title.replace(/[\s.,;:]+$/, '');
  return title || String(rawTitle || '').trim();
}

function cleanBnAuthorServer(rawAuthor) {
  let author = String(rawAuthor || '').trim();
  author = author.replace(/\s*\(\s*\d{4}[^)]*\)/g, '');
  const commaIndex = author.indexOf(',');
  if (commaIndex !== -1) {
    const lastName = author.slice(0, commaIndex).replace(/[\s.,;:]+$/, '').trim();
    const rest = author.slice(commaIndex + 1).trim();
    const firstName = (rest.split(/\s+/)[0] || '').replace(/[\s.,;:]+$/, '');
    author = firstName ? `${firstName} ${lastName}` : lastName;
  }
  author = author.replace(/[\s.,;:]+$/, '');
  return author || String(rawAuthor || '').trim();
}

function upgradeImageUrl(url) {
  if (!url || typeof url !== 'string') return null;
  let cleaned = url.trim();
  if (cleaned.startsWith('http://')) {
    cleaned = 'https://' + cleaned.slice(7);
  }
  return cleaned;
}

async function fetchJsonWithTimeout(url, timeoutMs = 4500) {
  const response = await fetch(url, {
    signal: AbortSignal.timeout(timeoutMs),
    headers: { 'User-Agent': 'Czytella/1.0 (+https://czytella.pl)' },
  });
  if (!response.ok) return null;
  return response.json();
}

async function checkOpenLibraryCoverExists(isbn) {
  const candidates = [
    `https://covers.openlibrary.org/b/isbn/${isbn}-L.jpg?default=false`,
    `https://covers.openlibrary.org/b/isbn/${isbn}-M.jpg?default=false`,
  ];
  for (const url of candidates) {
    try {
      const res = await fetch(url, {
        method: 'HEAD',
        signal: AbortSignal.timeout(3000),
      });
      if (res.ok) return url;
    } catch (_) {}
  }
  return null;
}

function isLikelyPolishServer(text) {
  if (!text || typeof text !== 'string') return false;
  if (/[ąćęłńóśźżĄĆĘŁŃÓŚŹŻ]/.test(text)) return true;
  return /\b(jest|sie|przez|powiesc|ksiazka|ktory|ktora|ktore|oraz|jako|dla|jego|jej|swiata|historia|opowiesc|autorstwa)\b/i.test(text);
}

async function translateToPolishServer(text) {
  const cleaned = stripHtmlServer(text);
  if (!cleaned) return null;
  if (isLikelyPolishServer(cleaned)) return cleaned;

  const truncated = cleaned.length > 1800 ? `${cleaned.slice(0, 1800)}...` : cleaned;
  try {
    const url = `https://translate.googleapis.com/translate_a/single?client=gtx&sl=auto&tl=pl&dt=t&q=${encodeURIComponent(truncated)}`;
    const data = await fetchJsonWithTimeout(url, 5000);
    if (Array.isArray(data) && Array.isArray(data[0])) {
      const translated = data[0]
        .map((part) => (Array.isArray(part) && typeof part[0] === 'string' ? part[0] : ''))
        .join('')
        .trim();
      if (translated.length >= 20) return translated;
    }
  } catch (_) {}
  return null;
}

async function fetchGoogleBooksInfo(query, { langRestrict = null } = {}) {
  try {
    const apiKey = (process.env.GOOGLE_BOOKS_API_KEY || '').trim();
    const keyParam = apiKey ? `&key=${encodeURIComponent(apiKey)}` : '';
    const langParam = langRestrict ? `&langRestrict=${encodeURIComponent(langRestrict)}` : '';
    const url = `https://www.googleapis.com/books/v1/volumes?q=${query}&maxResults=3${langParam}${keyParam}`;
    const data = await fetchJsonWithTimeout(url, 4500);
    if (!data || !Array.isArray(data.items) || data.items.length === 0) return null;

    let best = null;
    for (const item of data.items) {
      const v = item.volumeInfo || {};
      const imageLinks = v.imageLinks || {};
      const cover = upgradeImageUrl(imageLinks.thumbnail || imageLinks.smallThumbnail);
      const description = typeof v.description === 'string' ? v.description.trim() : '';
      const isPolish = v.language === 'pl' || isLikelyPolishServer(description);
      const score = (description ? (isPolish ? 4 : 2) : 0) + (cover ? 2 : 0) + (v.title ? 1 : 0);
      if (!best || score > best.score) {
        best = {
          score,
          title: v.title || null,
          authors: Array.isArray(v.authors) && v.authors.length ? v.authors.join(', ') : null,
          description,
          coverUrl: cover,
          publisher: v.publisher || null,
          pageCount: typeof v.pageCount === 'number' ? v.pageCount : null,
          publishYear: typeof v.publishedDate === 'string' && v.publishedDate.length >= 4
            ? parseInt(v.publishedDate.slice(0, 4), 10) || null
            : null,
          categories: Array.isArray(v.categories) ? v.categories : [],
        };
      }
    }
    return best;
  } catch (_) {
    return null;
  }
}

async function fetchBibliotekaNarodowaInfo(isbn) {
  try {
    const data = await fetchJsonWithTimeout(
      `https://data.bn.org.pl/api/institutions/bibs.json?isbnIssn=${encodeURIComponent(isbn)}`,
      4500
    );
    const bibs = data && Array.isArray(data.bibs) ? data.bibs : [];
    if (bibs.length === 0) return null;
    const first = bibs[0];
    if (!first.title) return null;
    let publishYear = null;
    if (first.publicationYear) {
      const m = String(first.publicationYear).match(/\b\d{4}\b/);
      if (m) publishYear = parseInt(m[0], 10) || null;
    }
    return {
      title: cleanBnTitleServer(first.title),
      author: first.author ? cleanBnAuthorServer(first.author) : null,
      publisher: first.publisher ? String(first.publisher).replace(/[\s.,;:]+$/, '') : null,
      publishYear,
      genre: first.genre || first.domain || null,
    };
  } catch (_) {
    return null;
  }
}

async function fetchOpenLibraryInfo(isbn) {
  try {
    const data = await fetchJsonWithTimeout(
      `https://openlibrary.org/api/books?bibkeys=ISBN:${encodeURIComponent(isbn)}&format=json&jscmd=data`,
      4500
    );
    const key = `ISBN:${isbn}`;
    if (!data || !data[key]) return null;
    const bookData = data[key];
    let publishYear = null;
    if (bookData.publish_date) {
      const m = String(bookData.publish_date).match(/\b\d{4}\b/);
      if (m) publishYear = parseInt(m[0], 10) || null;
    }
    let description = '';
    try {
      const edition = await fetchJsonWithTimeout(
        `https://openlibrary.org/isbn/${encodeURIComponent(isbn)}.json`,
        3000
      );
      if (edition) {
        if (typeof edition.description === 'string') {
          description = edition.description.trim();
        } else if (edition.description && typeof edition.description.value === 'string') {
          description = edition.description.value.trim();
        }
        if (!description && Array.isArray(edition.works) && edition.works[0]?.key) {
          const work = await fetchJsonWithTimeout(
            `https://openlibrary.org${edition.works[0].key}.json`,
            3000
          );
          if (work) {
            if (typeof work.description === 'string') {
              description = work.description.trim();
            } else if (work.description && typeof work.description.value === 'string') {
              description = work.description.value.trim();
            }
          }
        }
      }
    } catch (_) {}

    return {
      title: bookData.title || null,
      author: Array.isArray(bookData.authors) && bookData.authors.length
        ? bookData.authors.map((a) => a.name).filter(Boolean).join(', ')
        : null,
      coverUrl: bookData.cover
        ? upgradeImageUrl(bookData.cover.large || bookData.cover.medium || bookData.cover.small)
        : null,
      pageCount: typeof bookData.number_of_pages === 'number' ? bookData.number_of_pages : null,
      publishYear,
      description,
    };
  } catch (_) {
    return null;
  }
}

// GET /api/isbn/:isbn
app.get('/api/isbn/:isbn', async (req, res) => {
  const isbn = normalizeIsbnServer(req.params.isbn);
  if (isbn.length !== 10 && isbn.length !== 13) {
    return res.status(400).json({ error: 'Invalid ISBN format' });
  }

  if (isbnLookupCache.has(isbn)) {
    return res.json(isbnLookupCache.get(isbn));
  }

  try {
    const [bnInfo, gbIsbnInfo, olInfo] = await Promise.all([
      fetchBibliotekaNarodowaInfo(isbn),
      fetchGoogleBooksInfo(`isbn:${encodeURIComponent(isbn)}`),
      fetchOpenLibraryInfo(isbn),
    ]);

    let title = bnInfo?.title || gbIsbnInfo?.title || olInfo?.title || null;
    let author = bnInfo?.author || gbIsbnInfo?.authors || olInfo?.author || null;
    let coverUrl = gbIsbnInfo?.coverUrl || olInfo?.coverUrl || null;
    const publisher = bnInfo?.publisher || gbIsbnInfo?.publisher || null;
    const publishYear = bnInfo?.publishYear || gbIsbnInfo?.publishYear || olInfo?.publishYear || null;
    const pageCount = gbIsbnInfo?.pageCount || olInfo?.pageCount || null;
    const categories = (gbIsbnInfo?.categories && gbIsbnInfo.categories.length > 0)
      ? gbIsbnInfo.categories
      : (bnInfo?.genre ? [bnInfo.genre] : ['Literatura']);

    // If we have title/author (e.g. from BN) but are missing cover, search Google Books by title+author
    if (title && !coverUrl) {
      const authorPart = author && !author.toLowerCase().includes('nieznan')
        ? `+inauthor:${encodeURIComponent(author)}`
        : '';
      const gbTitleInfo = await fetchGoogleBooksInfo(
        `intitle:${encodeURIComponent(title)}${authorPart}`
      );
      if (gbTitleInfo && gbTitleInfo.coverUrl) {
        coverUrl = gbTitleInfo.coverUrl;
      }
    }

    if (!coverUrl) {
      coverUrl = await checkOpenLibraryCoverExists(isbn);
    }

    if (!title) {
      return res.json({ found: false, isbn });
    }

    const payload = {
      found: true,
      book: {
        isbn,
        title,
        author: author || 'Autor nieznany',
        description: '',
        coverUrl,
        publisher,
        publishYear,
        pageCount,
        categories,
      },
    };

    if (isbnLookupCache.size >= 500) {
      const oldestKey = isbnLookupCache.keys().next().value;
      isbnLookupCache.delete(oldestKey);
    }
    isbnLookupCache.set(isbn, payload);
    return res.json(payload);
  } catch (err) {
    console.error('ISBN lookup error:', err.message);
    return res.status(500).json({ error: 'ISBN lookup failed' });
  }
});

const PLACEHOLDER_ISBN = '9788300000000';
const descriptionLookupCache = new Map();

function stripHtmlServer(raw) {
  if (!raw || typeof raw !== 'string') return '';
  return raw
    .replace(/<br\s*\/?>/gi, '\n')
    .replace(/<[^>]*>/g, '')
    .replace(/\n{3,}/g, '\n\n')
    .trim();
}

function cleanQueryPartServer(raw) {
  if (!raw || typeof raw !== 'string') return '';
  return raw.replace(/[/]+$/g, '').replace(/\s+/g, ' ').trim();
}

async function fetchOpenLibraryDescriptionServer({ isbn, title, author }) {
  if (isbn && isbn.length >= 10 && isbn !== PLACEHOLDER_ISBN) {
    const ol = await fetchOpenLibraryInfo(isbn);
    const cleaned = stripHtmlServer(ol?.description || '');
    if (cleaned.length >= 30) return cleaned;
  }

  if (!title) return null;
  try {
    const q = author ? `${title} ${author}` : title;
    const data = await fetchJsonWithTimeout(
      `https://openlibrary.org/search.json?q=${encodeURIComponent(q)}&limit=3`,
      4500
    );
    const docs = Array.isArray(data?.docs) ? data.docs : [];
    for (const doc of docs) {
      if (typeof doc?.key !== 'string' || !doc.key.startsWith('/works/')) continue;
      const work = await fetchJsonWithTimeout(
        `https://openlibrary.org${doc.key}.json`,
        3500
      );
      if (!work) continue;
      const rawDesc = typeof work.description === 'string'
        ? work.description
        : (work.description && typeof work.description.value === 'string' ? work.description.value : '');
      const cleaned = stripHtmlServer(rawDesc);
      if (cleaned.length >= 30) return cleaned;
    }
  } catch (_) {}
  return null;
}

async function fetchPolishWikipediaDescriptionServer({ title, author }) {
  if (!title) return null;

  const trySummary = async (pageTitle) => {
    try {
      const slug = encodeURIComponent(pageTitle.replace(/\s+/g, '_'));
      const data = await fetchJsonWithTimeout(
        `https://pl.wikipedia.org/api/rest_v1/page/summary/${slug}`,
        4000
      );
      if (data?.type === 'standard' && typeof data.extract === 'string') {
        const text = data.extract.trim();
        if (text.length >= 60) return text;
      }
    } catch (_) {}
    return null;
  };

  const direct = await trySummary(title);
  if (direct) return direct;

  try {
    const searchQuery = [title, author, 'powieść'].filter(Boolean).join(' ');
    const searchData = await fetchJsonWithTimeout(
      `https://pl.wikipedia.org/w/api.php?action=query&list=search&srsearch=${encodeURIComponent(searchQuery)}&format=json&srlimit=5`,
      4500
    );
    const hits = Array.isArray(searchData?.query?.search) ? searchData.query.search : [];
    const lowerTitle = title.toLowerCase();
    const lowerAuthor = (author || '').toLowerCase();

    const ranked = [...hits].sort((a, b) => {
      const aTitle = String(a?.title || '').toLowerCase();
      const bTitle = String(b?.title || '').toLowerCase();
      const aExact = aTitle.includes(lowerTitle) ? 1 : 0;
      const bExact = bTitle.includes(lowerTitle) ? 1 : 0;
      return bExact - aExact;
    });

    for (const hit of ranked) {
      const hitTitle = String(hit?.title || '').trim();
      if (!hitTitle) continue;
      if (lowerAuthor && hitTitle.toLowerCase() === lowerAuthor) continue;
      const summary = await trySummary(hitTitle);
      if (summary) return summary;
    }
  } catch (_) {}

  return null;
}

// GET /api/books/description?isbn=...&title=...&author=...
app.get('/api/books/description', async (req, res) => {
  const isbn = normalizeIsbnServer(req.query.isbn || '');
  const title = cleanQueryPartServer(req.query.title || '');
  const author = cleanQueryPartServer(req.query.author || '');

  const hasRealIsbn = isbn.length >= 10 && isbn !== PLACEHOLDER_ISBN;
  if (!hasRealIsbn && !title) {
    return res.status(400).json({ error: 'Missing isbn or title' });
  }

  const cacheKey = hasRealIsbn
    ? `isbn:${isbn}`
    : `ta:${title.toLowerCase()}|${author.toLowerCase()}`;
  if (descriptionLookupCache.has(cacheKey)) {
    return res.json(descriptionLookupCache.get(cacheKey));
  }

  try {
    let description = null;
    let source = null;

    // 1. Native Polish Google Books (by ISBN, then title+author)
    if (hasRealIsbn) {
      const gbPlIsbn = await fetchGoogleBooksInfo(
        `isbn:${encodeURIComponent(isbn)}`,
        { langRestrict: 'pl' }
      );
      const cleaned = stripHtmlServer(gbPlIsbn?.description || '');
      if (cleaned.length >= 30 && isLikelyPolishServer(cleaned)) {
        description = cleaned;
        source = 'google_books_pl_isbn';
      }
    }

    const authorPart = author && !author.toLowerCase().includes('nieznan')
      ? `+inauthor:${encodeURIComponent(author)}`
      : '';

    if (!description && title) {
      const gbPlTitle = await fetchGoogleBooksInfo(
        `intitle:${encodeURIComponent(title)}${authorPart}`,
        { langRestrict: 'pl' }
      );
      const cleaned = stripHtmlServer(gbPlTitle?.description || '');
      if (cleaned.length >= 30 && isLikelyPolishServer(cleaned)) {
        description = cleaned;
        source = 'google_books_pl_title';
      }
    }

    // 2. Native Polish Wikipedia
    if (!description && title) {
      const wikiDesc = await fetchPolishWikipediaDescriptionServer({ title, author });
      if (wikiDesc) {
        description = wikiDesc;
        source = 'wikipedia_pl';
      }
    }

    // 3. Fallback to any-language Google Books / OpenLibrary and translate to Polish
    if (!description) {
      let rawFallback = null;
      let fallbackSource = null;

      if (hasRealIsbn) {
        const gbIsbn = await fetchGoogleBooksInfo(`isbn:${encodeURIComponent(isbn)}`);
        const cleaned = stripHtmlServer(gbIsbn?.description || '');
        if (cleaned.length >= 30) {
          rawFallback = cleaned;
          fallbackSource = 'google_books_isbn';
        }
      }

      if (!rawFallback && title) {
        const gbTitle = await fetchGoogleBooksInfo(`intitle:${encodeURIComponent(title)}${authorPart}`);
        const cleaned = stripHtmlServer(gbTitle?.description || '');
        if (cleaned.length >= 30) {
          rawFallback = cleaned;
          fallbackSource = 'google_books_title';
        }
      }

      if (!rawFallback) {
        const olDesc = await fetchOpenLibraryDescriptionServer({
          isbn: hasRealIsbn ? isbn : '',
          title,
          author,
        });
        if (olDesc) {
          rawFallback = olDesc;
          fallbackSource = 'openlibrary';
        }
      }

      if (rawFallback) {
        const polishDesc = await translateToPolishServer(rawFallback);
        if (polishDesc) {
          description = polishDesc;
          source = isLikelyPolishServer(rawFallback)
            ? fallbackSource
            : `${fallbackSource}_translated_pl`;
        }
      }
    }

    const payload = { found: Boolean(description), description: description || null, source };
    if (description) {
      if (descriptionLookupCache.size >= 500) {
        const oldestKey = descriptionLookupCache.keys().next().value;
        descriptionLookupCache.delete(oldestKey);
      }
      descriptionLookupCache.set(cacheKey, payload);
    }
    return res.json(payload);
  } catch (err) {
    console.error('Book description lookup error:', err.message);
    return res.status(500).json({ error: 'Description lookup failed' });
  }
});

const ALLOWED_COVER_HOSTS = new Set([
  'books.google.com',
  'books.googleusercontent.com',
  'lh3.googleusercontent.com',
  'covers.openlibrary.org',
  'archive.org',
  'firebasestorage.googleapis.com',
  'storage.googleapis.com',
]);

const COVER_PROXY_MAX_ENTRIES = 200;
const COVER_PROXY_MAX_BYTES = 32 * 1024 * 1024;
const COVER_PROXY_TTL_MS = 60 * 60 * 1000;
const coverProxyCache = new Map();
const coverProxyInFlight = new Map();
let coverProxyCacheBytes = 0;

function getCachedCover(url) {
  const entry = coverProxyCache.get(url);
  if (!entry) return null;
  if (Date.now() - entry.cachedAt > COVER_PROXY_TTL_MS) {
    coverProxyCache.delete(url);
    coverProxyCacheBytes -= entry.buffer.length;
    return null;
  }
  // Refresh LRU order
  coverProxyCache.delete(url);
  coverProxyCache.set(url, entry);
  return entry;
}

function setCachedCover(url, buffer, contentType) {
  if (!buffer || buffer.length === 0 || buffer.length > 4 * 1024 * 1024) return;
  const existing = coverProxyCache.get(url);
  if (existing) {
    coverProxyCache.delete(url);
    coverProxyCacheBytes -= existing.buffer.length;
  }
  while (
    coverProxyCache.size >= COVER_PROXY_MAX_ENTRIES ||
    coverProxyCacheBytes + buffer.length > COVER_PROXY_MAX_BYTES
  ) {
    const oldestKey = coverProxyCache.keys().next().value;
    if (!oldestKey) break;
    const oldest = coverProxyCache.get(oldestKey);
    coverProxyCache.delete(oldestKey);
    if (oldest) coverProxyCacheBytes -= oldest.buffer.length;
  }
  coverProxyCache.set(url, {
    buffer,
    contentType,
    cachedAt: Date.now(),
  });
  coverProxyCacheBytes += buffer.length;
}

// GET /api/cover-proxy?url=...
app.get('/api/cover-proxy', async (req, res) => {
  try {
    const rawUrl = String(req.query.url || '').trim();
    if (!rawUrl) {
      return res.status(400).send('Missing url');
    }
    const parsed = new URL(rawUrl);
    if ((parsed.protocol !== 'https:' && parsed.protocol !== 'http:') ||
        !ALLOWED_COVER_HOSTS.has(parsed.hostname.toLowerCase())) {
      return res.status(403).send('Host not allowed');
    }

    const targetUrl = parsed.toString();
    const cached = getCachedCover(targetUrl);
    if (cached) {
      res.setHeader('Access-Control-Allow-Origin', '*');
      res.setHeader('Content-Type', cached.contentType);
      res.setHeader('Cache-Control', 'public, max-age=604800, stale-while-revalidate=86400');
      res.setHeader('X-Cover-Cache', 'HIT');
      return res.send(cached.buffer);
    }

    let pending = coverProxyInFlight.get(targetUrl);
    if (!pending) {
      pending = (async () => {
        const upstream = await fetch(targetUrl, {
          signal: AbortSignal.timeout(5000),
          headers: { 'User-Agent': 'Czytella/1.0 (+https://czytella.pl)' },
        });
        if (!upstream.ok) {
          return { status: upstream.status };
        }
        const contentType = upstream.headers.get('content-type') || 'image/jpeg';
        const arrayBuffer = await upstream.arrayBuffer();
        const buffer = Buffer.from(arrayBuffer);
        setCachedCover(targetUrl, buffer, contentType);
        return { status: 200, buffer, contentType };
      })().finally(() => {
        coverProxyInFlight.delete(targetUrl);
      });
      coverProxyInFlight.set(targetUrl, pending);
    }

    const result = await pending;
    if (result.status !== 200) {
      return res.status(result.status).send('Upstream error');
    }

    res.setHeader('Access-Control-Allow-Origin', '*');
    res.setHeader('Content-Type', result.contentType);
    res.setHeader('Cache-Control', 'public, max-age=604800, stale-while-revalidate=86400');
    res.setHeader('X-Cover-Cache', 'MISS');
    return res.send(result.buffer);
  } catch (err) {
    return res.status(502).send('Cover proxy failed');
  }
});

const uploadCoverMiddleware = multer({
  storage: multer.memoryStorage(),
  limits: { fileSize: MAX_COVER_SIZE_BYTES },
});

// POST /api/uploads/cover - Upload book cover image to Firebase Storage
app.post('/api/uploads/cover', requireAuth(), writeApiRateLimiter, (req, res) => {
  uploadCoverMiddleware.single('file')(req, res, async (multerErr) => {
    if (multerErr) {
      if (multerErr.code === 'LIMIT_FILE_SIZE') {
        return res.status(400).json({
          error: 'Zdjęcie jest zbyt duże. Maksymalny rozmiar to 5 MB.',
        });
      }
      return res.status(400).json({
        error: `Błąd przesyłania pliku: ${multerErr.message}`,
      });
    }

    if (!isFirebaseStorageConfigured()) {
      return res.status(503).json({
        error: 'Przesyłanie zdjęć nie jest jeszcze skonfigurowane na serwerze (brak Firebase Storage).',
      });
    }

    const userId = String(req.body?.userId || req.headers['x-user-id'] || '').trim();
    if (!userId) {
      return res.status(401).json({
        error: 'Zaloguj się, aby przesłać zdjęcie.',
      });
    }

    if (pool) {
      try {
        const userRes = await pool.query(
          'SELECT id, is_blocked FROM users WHERE id = $1 LIMIT 1',
          [userId]
        );
        if (userRes.rows.length === 0) {
          return res.status(401).json({
            error: 'Nieprawidłowa sesja użytkownika. Zaloguj się ponownie.',
          });
        }
        if (userRes.rows[0].is_blocked) {
          return res.status(403).json({
            error: 'Twoje konto zostało zablokowane i nie może przesyłać zdjęć.',
          });
        }
      } catch (dbErr) {
        console.error('Upload user check error:', dbErr.message);
        return res.status(500).json({ error: 'Błąd weryfikacji użytkownika.' });
      }
    }

    const validation = validateUploadFile(req.file);
    if (!validation.ok) {
      return res.status(validation.status).json({ error: validation.error });
    }

    try {
      const uploaded = await uploadCoverImage({
        buffer: req.file.buffer,
        mimetype: req.file.mimetype,
        userId,
      });
      return res.status(201).json(uploaded);
    } catch (err) {
      console.error('Firebase Storage upload error:', err);
      return res.status(500).json({
        error: 'Nie udało się zapisać zdjęcia w Firebase Storage.',
        details: err && err.message ? err.message : undefined,
      });
    }
  });
});

// POST /api/listings
app.post('/api/listings', requireAuth(), writeApiRateLimiter, async (req, res) => {
  const listing = req.body;
  if (!listing || !listing.id) {
    return res.status(400).json({ error: 'Invalid listing object' });
  }

  const bookPayload = listing.book || {};
  const modResult = moderatePayload(
    {
      title: bookPayload.title,
      author: bookPayload.author,
      category: bookPayload.category,
      description: bookPayload.description,
      exchangePreferences: listing.exchangePreferences,
      rarityNote: listing.rarityNote,
      city: listing.city,
      district: listing.district,
      sellerName: listing.sellerName,
    },
    { coverUrl: bookPayload.coverUrl }
  );
  if (!modResult.ok) {
    return res.status(400).json({
      error: modResult.reason,
      code: 'CONTENT_MODERATION_BLOCKED',
      category: modResult.category,
      field: modResult.field,
    });
  }
  const auctionSetupCheck = validateAuctionSetup(listing);
  if (!auctionSetupCheck.ok) {
    return res.status(400).json({ error: auctionSetupCheck.error });
  }
  if (bookPayload.coverUrl) {
    const extImgCheck = await checkImageWithExternalApiIfConfigured(bookPayload.coverUrl);
    if (!extImgCheck.ok) {
      return res.status(400).json({
        error: extImgCheck.reason,
        code: 'CONTENT_MODERATION_BLOCKED',
        category: extImgCheck.category,
        field: 'coverUrl',
      });
    }
  }

  if (pool) {
    try {
      if (listing.sellerId) {
        const checkBlocked = await pool.query(
          'SELECT is_blocked FROM users WHERE (id = $1 OR name = $2) AND is_blocked = true LIMIT 1',
          [listing.sellerId, listing.sellerName || '']
        );
        if (checkBlocked.rows.length > 0) {
          return res.status(403).json({ error: 'Konto zostało zablokowane przez administratora.' });
        }
      }
      const book = listing.book || {};
      const query = `
        INSERT INTO listings (
          id, title, author, isbn, cover_url, category, condition,
          seller_id, seller_name, seller_rating, completed_exchanges_count,
          city, district, latitude, longitude, type, price, exchange_preferences,
          raw_json, created_at
        ) VALUES (
          $1, $2, $3, $4, $5, $6, $7,
          $8, $9, $10, $11,
          $12, $13, $14, $15, $16, $17, $18,
          $19, $20
        )
        ON CONFLICT (id) DO UPDATE SET
          title = EXCLUDED.title,
          author = EXCLUDED.author,
          isbn = EXCLUDED.isbn,
          cover_url = EXCLUDED.cover_url,
          category = EXCLUDED.category,
          condition = EXCLUDED.condition,
          city = EXCLUDED.city,
          district = EXCLUDED.district,
          latitude = EXCLUDED.latitude,
          longitude = EXCLUDED.longitude,
          type = EXCLUDED.type,
          price = EXCLUDED.price,
          exchange_preferences = EXCLUDED.exchange_preferences,
          raw_json = EXCLUDED.raw_json;
      `;
      const values = [
        listing.id,
        book.title || 'Bez tytułu',
        book.author || 'Nieznany',
        book.isbn,
        book.coverUrl,
        book.category,
        book.condition,
        listing.sellerId || 'unknown',
        listing.sellerName || 'Anonimowy Czytelnik',
        listing.sellerRating || 4.9,
        listing.completedExchangesCount || 0,
        listing.city || 'Warszawa',
        listing.district,
        listing.latitude || 52.2297,
        listing.longitude || 21.0122,
        listing.type || 'both',
        listing.price,
        listing.exchangePreferences,
        JSON.stringify(listing),
        listing.createdAt ? new Date(listing.createdAt) : new Date()
      ];

      const existingListingRes = await pool.query(
        'SELECT id FROM listings WHERE id = $1 LIMIT 1',
        [listing.id]
      );
      const isNewListing = existingListingRes.rows.length === 0;

      await pool.query(query, values);
      if (isNewListing && listing.sellerId) {
        notifySellerFollowers(listing).catch((e) =>
          console.error('notifySellerFollowers error:', e.message)
        );
      }
      return res.status(201).json(listing);
    } catch (err) {
      console.error('Error saving listing to DB:', err.message);
      return res.status(500).json({ error: 'Failed to save listing: ' + err.message });
    }
  }

  const existedInMemory = inMemoryListings.some(l => l.id === listing.id);
  inMemoryListings = inMemoryListings.filter(l => l.id !== listing.id);
  inMemoryListings.unshift(listing);
  if (!existedInMemory && listing.sellerId) {
    notifySellerFollowers(listing).catch((e) =>
      console.error('notifySellerFollowers error:', e.message)
    );
  }
  res.status(201).json(listing);
});

// PUT /api/listings/:id
app.put('/api/listings/:id', requireAuth(), writeApiRateLimiter, async (req, res) => {
  const { id } = req.params;
  const listing = req.body;

  const existingListing = await findListingById(id);
  if (existingListing && !isOwnerOrAdmin(req, { userId: existingListing.sellerId })) {
    return res.status(403).json({
      error: 'Brak uprawnień do edycji tego ogłoszenia.',
      code: 'FORBIDDEN',
    });
  }

  const bookPayload = (listing && listing.book) || {};
  const modResult = moderatePayload(
    {
      title: bookPayload.title,
      author: bookPayload.author,
      category: bookPayload.category,
      description: bookPayload.description,
      exchangePreferences: listing && listing.exchangePreferences,
      city: listing && listing.city,
      district: listing && listing.district,
      sellerName: listing && listing.sellerName,
    },
    { coverUrl: bookPayload.coverUrl }
  );
  if (!modResult.ok) {
    return res.status(400).json({
      error: modResult.reason,
      code: 'CONTENT_MODERATION_BLOCKED',
      category: modResult.category,
      field: modResult.field,
    });
  }
  if (bookPayload.coverUrl) {
    const extImgCheck = await checkImageWithExternalApiIfConfigured(bookPayload.coverUrl);
    if (!extImgCheck.ok) {
      return res.status(400).json({
        error: extImgCheck.reason,
        code: 'CONTENT_MODERATION_BLOCKED',
        category: extImgCheck.category,
        field: 'coverUrl',
      });
    }
  }

  if (pool) {
    try {
      const book = listing.book || {};
      const sellerName = listing.sellerName || 'Anonimowy Czytelnik';
      const sellerId = listing.sellerId || 'unknown';
      const cleanListing = { ...listing, sellerName, sellerId };
      const query = `
        UPDATE listings SET
          title = $2,
          author = $3,
          isbn = $4,
          cover_url = $5,
          category = $6,
          condition = $7,
          city = $8,
          district = $9,
          latitude = $10,
          longitude = $11,
          type = $12,
          price = $13,
          exchange_preferences = $14,
          seller_name = $15,
          seller_id = $16,
          raw_json = $17
        WHERE id = $1
      `;
      const values = [
        id,
        book.title || 'Bez tytułu',
        book.author || 'Nieznany',
        book.isbn,
        book.coverUrl,
        book.category,
        book.condition,
        listing.city || 'Warszawa',
        listing.district,
        listing.latitude || 52.2297,
        listing.longitude || 21.0122,
        listing.type || 'both',
        listing.price,
        listing.exchangePreferences,
        sellerName,
        sellerId,
        JSON.stringify(cleanListing)
      ];
      await pool.query(query, values);
      return res.json(cleanListing);
    } catch (err) {
      console.error('Error updating listing in DB:', err.message);
      return res.status(500).json({ error: 'Failed to update listing' });
    }
  }

  const idx = inMemoryListings.findIndex(l => l.id === id);
  if (idx !== -1) inMemoryListings[idx] = listing;
  res.json(listing);
});

// DELETE /api/listings/:id
app.delete('/api/listings/:id', requireAuth(), writeApiRateLimiter, async (req, res) => {
  const { id } = req.params;
  const existingListing = await findListingById(id);
  if (existingListing && !isOwnerOrAdmin(req, { userId: existingListing.sellerId })) {
    return res.status(403).json({
      error: 'Brak uprawnień do usunięcia tego ogłoszenia.',
      code: 'FORBIDDEN',
    });
  }
  if (pool) {
    try {
      await pool.query('DELETE FROM listing_favorites WHERE listing_id = $1', [id]);
      await pool.query('DELETE FROM auction_bids WHERE listing_id = $1', [id]);
      await pool.query('DELETE FROM listings WHERE id = $1', [id]);
      return res.json({ success: true, id });
    } catch (err) {
      console.error('Error deleting listing from DB:', err.message);
      return res.status(500).json({ error: 'Failed to delete listing' });
    }
  }

  inMemoryAuctionBids = inMemoryAuctionBids.filter(b => b.listingId !== id);
  inMemoryListings = inMemoryListings.filter(l => l.id !== id);
  res.json({ success: true, id });
});

// GET /api/listings/:id/bids
app.get('/api/listings/:id/bids', async (req, res) => {
  const { id } = req.params;
  if (pool) {
    try {
      const { rows } = await pool.query(
        `SELECT b.id, b.listing_id, b.bidder_id, b.bidder_name, b.amount, b.created_at,
                u.avatar_url AS bidder_avatar_url
         FROM auction_bids b
         LEFT JOIN users u ON u.id = b.bidder_id
         WHERE b.listing_id = $1
         ORDER BY b.amount DESC, b.created_at DESC
         LIMIT 50`,
        [id]
      );
      return res.json(rows.map(r => ({
        id: r.id,
        listingId: r.listing_id,
        bidderId: r.bidder_id,
        bidderName: r.bidder_name,
        bidderAvatarUrl: r.bidder_avatar_url || null,
        amount: Number(r.amount),
        createdAt: r.created_at instanceof Date ? r.created_at.toISOString() : r.created_at,
      })));
    } catch (err) {
      console.error('Error fetching auction bids:', err.message);
      return res.status(500).json({ error: 'Nie udało się pobrać historii licytacji.' });
    }
  }

  const bids = inMemoryAuctionBids
    .filter(b => b.listingId === id)
    .sort((a, b) => b.amount - a.amount || new Date(b.createdAt) - new Date(a.createdAt));
  return res.json(bids);
});

// POST /api/listings/:id/bids
app.post('/api/listings/:id/bids', requireAuth(), writeApiRateLimiter, async (req, res) => {
  const { id } = req.params;
  const { bidderId, bidderName, amount } = req.body || {};

  if (pool) {
    const client = await pool.connect();
    try {
      await client.query('BEGIN');
      const listingRes = await client.query(
        'SELECT raw_json, is_sold, seller_id FROM listings WHERE id = $1 FOR UPDATE',
        [id]
      );
      if (listingRes.rows.length === 0) {
        await client.query('ROLLBACK');
        return res.status(404).json({ error: 'Nie znaleziono ogłoszenia.' });
      }
      const row = listingRes.rows[0];
      const currentListing = {
        ...(row.raw_json || {}),
        id,
        isSold: Boolean(row.is_sold),
        sellerId: row.raw_json?.sellerId || row.seller_id,
      };

      const checkBlocked = await client.query(
        'SELECT is_blocked FROM users WHERE id = $1 AND is_blocked = true LIMIT 1',
        [String(bidderId || '')]
      );
      if (checkBlocked.rows.length > 0) {
        await client.query('ROLLBACK');
        return res.status(403).json({ error: 'Konto zostało zablokowane przez administratora.' });
      }

      const validation = validateBidInput({
        listing: currentListing,
        bidderId,
        bidderName,
        amount,
      });
      if (!validation.ok) {
        await client.query('ROLLBACK');
        return res.status(validation.status).json({
          error: validation.error,
          minNextBid: validation.minNextBid,
        });
      }

      const prevBidderId = currentListing.highestBidderId;
      const updatedListing = applyBidToListing(currentListing, {
        bidderId: validation.bidderId,
        bidderName: validation.bidderName,
        amount: validation.amount,
      });

      const bidId = `bid_${Date.now()}_${Math.random().toString(36).slice(2, 8)}`;
      const createdAt = new Date();
      await client.query(
        `INSERT INTO auction_bids (id, listing_id, bidder_id, bidder_name, amount, created_at)
         VALUES ($1, $2, $3, $4, $5, $6)`,
        [bidId, id, validation.bidderId, validation.bidderName, validation.amount, createdAt]
      );
      await client.query(
        'UPDATE listings SET price = $1, raw_json = $2 WHERE id = $3',
        [validation.amount, JSON.stringify(updatedListing), id]
      );
      await client.query('COMMIT');

      const bookTitle = updatedListing.book?.title || 'Książka';
      if (prevBidderId && prevBidderId !== validation.bidderId) {
        const prevUser = await pool.query('SELECT email FROM users WHERE id = $1 LIMIT 1', [prevBidderId]);
        if (prevUser.rows[0]?.email) {
          createSystemNotification({
            targetEmail: prevUser.rows[0].email,
            title: '🔨 Przebito Twoją ofertę!',
            message: `Ktoś przebił Twoją ofertę w aukcji „${bookTitle}”. Aktualna cena: ${validation.amount.toFixed(2)} zł.`,
            type: 'warning',
          }).catch(() => {});
        }
      }
      if (updatedListing.sellerId) {
        const sellerUser = await pool.query('SELECT email FROM users WHERE id = $1 LIMIT 1', [updatedListing.sellerId]);
        if (sellerUser.rows[0]?.email) {
          createSystemNotification({
            targetEmail: sellerUser.rows[0].email,
            title: '🔨 Nowa oferta w Twojej aukcji',
            message: `${validation.bidderName} zalicytował(a) ${validation.amount.toFixed(2)} zł za „${bookTitle}”.`,
            type: 'info',
          }).catch(() => {});
        }
      }

      return res.status(201).json({
        listing: updatedListing,
        bid: {
          id: bidId,
          listingId: id,
          bidderId: validation.bidderId,
          bidderName: validation.bidderName,
          amount: validation.amount,
          createdAt: createdAt.toISOString(),
        },
      });
    } catch (err) {
      await client.query('ROLLBACK').catch(() => {});
      console.error('Error placing auction bid:', err.message);
      return res.status(500).json({ error: 'Nie udało się złożyć oferty.' });
    } finally {
      client.release();
    }
  }

  const idx = inMemoryListings.findIndex(l => l.id === id);
  if (idx === -1) {
    return res.status(404).json({ error: 'Nie znaleziono ogłoszenia.' });
  }
  const currentListing = inMemoryListings[idx];
  const validation = validateBidInput({
    listing: currentListing,
    bidderId,
    bidderName,
    amount,
  });
  if (!validation.ok) {
    return res.status(validation.status).json({
      error: validation.error,
      minNextBid: validation.minNextBid,
    });
  }

  const updatedListing = applyBidToListing(currentListing, {
    bidderId: validation.bidderId,
    bidderName: validation.bidderName,
    amount: validation.amount,
  });
  inMemoryListings[idx] = updatedListing;

  const bid = {
    id: `bid_${Date.now()}_${Math.random().toString(36).slice(2, 8)}`,
    listingId: id,
    bidderId: validation.bidderId,
    bidderName: validation.bidderName,
    amount: validation.amount,
    createdAt: new Date().toISOString(),
  };
  inMemoryAuctionBids.unshift(bid);

  return res.status(201).json({ listing: updatedListing, bid });
});

// POST /api/listings/:id/view
app.post('/api/listings/:id/view', async (req, res) => {
  const { id } = req.params;
  const viewerId = (req.body?.viewerId || '').toString().trim();

  if (pool) {
    try {
      const existing = await pool.query(
        'SELECT seller_id, COALESCE(views_count, 0)::int AS views_count FROM listings WHERE id = $1 LIMIT 1',
        [id]
      );
      if (existing.rows.length === 0) {
        return res.status(404).json({ error: 'Listing not found' });
      }
      const row = existing.rows[0];
      if (viewerId && row.seller_id === viewerId) {
        return res.json({ success: true, viewsCount: Number(row.views_count || 0), skippedOwner: true });
      }
      const updated = await pool.query(
        'UPDATE listings SET views_count = COALESCE(views_count, 0) + 1 WHERE id = $1 RETURNING COALESCE(views_count, 0)::int AS views_count',
        [id]
      );
      return res.json({ success: true, viewsCount: Number(updated.rows[0].views_count || 0) });
    } catch (err) {
      console.error('Error incrementing listing view:', err.message);
      return res.status(500).json({ error: 'Failed to record view' });
    }
  }

  const item = inMemoryListings.find(l => l.id === id);
  if (!item) return res.status(404).json({ error: 'Listing not found' });
  if (!viewerId || item.sellerId !== viewerId) {
    item.viewsCount = (item.viewsCount || 0) + 1;
  }
  return res.json({ success: true, viewsCount: item.viewsCount || 0 });
});

// POST /api/listings/:id/favorite
app.post('/api/listings/:id/favorite', requireAuth(), writeApiRateLimiter, async (req, res) => {
  const { id } = req.params;
  const userId = (req.body?.userId || '').toString().trim();
  if (!userId) {
    return res.status(400).json({ error: 'Wymagane zalogowanie, aby obserwować książkę.' });
  }

  if (pool) {
    try {
      const existing = await pool.query(
        'SELECT 1 FROM listing_favorites WHERE listing_id = $1 AND user_id = $2 LIMIT 1',
        [id, userId]
      );
      let isFavorited;
      if (existing.rows.length > 0) {
        await pool.query(
          'DELETE FROM listing_favorites WHERE listing_id = $1 AND user_id = $2',
          [id, userId]
        );
        isFavorited = false;
      } else {
        await pool.query(
          'INSERT INTO listing_favorites (listing_id, user_id) VALUES ($1, $2) ON CONFLICT DO NOTHING',
          [id, userId]
        );
        isFavorited = true;
      }
      const countRes = await pool.query(
        'SELECT COUNT(*)::int AS cnt FROM listing_favorites WHERE listing_id = $1',
        [id]
      );
      return res.json({
        success: true,
        isFavorited,
        favoritesCount: Number(countRes.rows[0]?.cnt || 0),
      });
    } catch (err) {
      console.error('Error toggling listing favorite:', err.message);
      return res.status(500).json({ error: 'Failed to toggle favorite' });
    }
  }

  return res.json({ success: true, isFavorited: true, favoritesCount: 1 });
});

// ── Google Search Console Verification ─────────────────────────────────────────
app.get('/googleaf4f33ce5f01eea5.html', (req, res) => {
  res.type('text/html');
  res.status(200).send('google-site-verification: googleaf4f33ce5f01eea5.html\n');
});

// ── Auth & Email Verification API ─────────────────────────────────────────────

// POST /api/auth/register
app.post('/api/auth/register', authRateLimiter, async (req, res) => {
  const { name, email, password, city, bio } = req.body || {};
  const cleanEmail = (email || '').trim().toLowerCase();
  const cleanName = (name || '').trim();
  const cleanCity = (city || 'Warszawa').trim() || 'Warszawa';
  const cleanBio = bio ? String(bio).trim() : null;

  if (!isValidEmail(cleanEmail)) {
    return res.status(400).json({ error: 'Podaj poprawny adres e-mail.' });
  }
  if (!cleanName) {
    return res.status(400).json({ error: 'Podaj imię lub pseudonim.' });
  }
  if (!password || String(password).length < 6) {
    return res.status(400).json({ error: 'Hasło musi mieć minimum 6 znaków.' });
  }

  const modResult = moderatePayload({ name: cleanName, city: cleanCity, bio: cleanBio });
  if (!modResult.ok) {
    return res.status(400).json({
      error: modResult.reason,
      code: 'CONTENT_MODERATION_BLOCKED',
      category: modResult.category,
      field: modResult.field,
    });
  }

  const passwordHash = hashPassword(password);
  const verificationCode = generateVerificationCode();
  const expiresAt = getVerificationExpiry();
  const isSuperAdminEmail = checkIsSuperAdminEmail(cleanEmail);
  const baseUrl = `${req.protocol}://${req.get('host')}`;

  if (pool) {
    try {
      const existing = await pool.query(
        'SELECT id, is_verified, is_blocked, is_admin, rating, completed_exchanges, created_at FROM users WHERE LOWER(email) = $1 LIMIT 1',
        [cleanEmail]
      );

      if (existing.rows.length > 0 && existing.rows[0].is_verified) {
        return res.status(409).json({
          error: 'Konto z tym adresem e-mail już istnieje. Zaloguj się.',
          code: 'EMAIL_ALREADY_REGISTERED',
        });
      }

      const id = existing.rows.length > 0 ? existing.rows[0].id : `user_${Date.now()}`;
      const createdAt = existing.rows.length > 0 ? existing.rows[0].created_at : new Date();
      const rating = existing.rows.length > 0 ? Number(existing.rows[0].rating || 5.0) : 5.0;
      const completedExchanges = existing.rows.length > 0 ? Number(existing.rows[0].completed_exchanges || 0) : 0;
      const isAdmin = isSuperAdminEmail || (existing.rows.length > 0 && !!existing.rows[0].is_admin);
      const isBlocked = isSuperAdminEmail ? false : (existing.rows.length > 0 && !!existing.rows[0].is_blocked);

      const profileJson = {
        id,
        name: cleanName,
        email: cleanEmail,
        city: cleanCity,
        bio: cleanBio,
        avatarUrl: null,
        createdAt: new Date(createdAt).toISOString(),
        rating,
        completedExchanges,
        isAdmin,
        isBlocked,
        isVerified: false,
      };

      await pool.query(
        `
        INSERT INTO users (
          id, email, name, city, bio, avatar_url, rating, completed_exchanges,
          is_admin, is_blocked, password_hash, is_verified, verification_code, verification_expires_at,
          raw_json, updated_at
        ) VALUES (
          $1, $2, $3, $4, $5, NULL, $6, $7, $8, $9, $10, false, $11, $12, $13, NOW()
        )
        ON CONFLICT (email) DO UPDATE SET
          name = EXCLUDED.name,
          city = EXCLUDED.city,
          bio = EXCLUDED.bio,
          password_hash = EXCLUDED.password_hash,
          is_verified = false,
          verification_code = EXCLUDED.verification_code,
          verification_expires_at = EXCLUDED.verification_expires_at,
          raw_json = EXCLUDED.raw_json,
          updated_at = NOW()
        `,
        [
          id, cleanEmail, cleanName, cleanCity, cleanBio, rating, completedExchanges,
          isAdmin, isBlocked, passwordHash, verificationCode, expiresAt, JSON.stringify(profileJson),
        ]
      );

      const emailResult = await sendVerificationEmail({
        email: cleanEmail,
        name: cleanName,
        code: verificationCode,
        baseUrl,
      });

      return res.status(existing.rows.length > 0 ? 200 : 201).json({
        success: true,
        requiresVerification: true,
        email: cleanEmail,
        emailSent: emailResult.sent,
        message: emailResult.sent
          ? 'Wysłaliśmy 6-cyfrowy kod weryfikacyjny na Twój adres e-mail.'
          : 'Konto utworzone. Skontaktuj się z administratorem lub sprawdź logi serwera, aby uzyskać kod weryfikacyjny.',
      });
    } catch (err) {
      console.error('Error registering user in DB:', err.message);
      return res.status(500).json({ error: 'Błąd serwera podczas rejestracji.' });
    }
  }

  // In-memory fallback
  const existingMem = inMemoryUsers[cleanEmail];
  if (existingMem && existingMem.isVerified) {
    return res.status(409).json({
      error: 'Konto z tym adresem e-mail już istnieje. Zaloguj się.',
      code: 'EMAIL_ALREADY_REGISTERED',
    });
  }

  const id = existingMem ? existingMem.id : `user_${Date.now()}`;
  inMemoryUsers[cleanEmail] = {
    id,
    name: cleanName,
    email: cleanEmail,
    city: cleanCity,
    bio: cleanBio,
    avatarUrl: null,
    createdAt: existingMem ? existingMem.createdAt : new Date().toISOString(),
    rating: existingMem ? existingMem.rating : 5.0,
    completedExchanges: existingMem ? existingMem.completedExchanges : 0,
    isAdmin: isSuperAdminEmail,
    isBlocked: false,
    isVerified: false,
    passwordHash,
    verificationCode,
    verificationExpiresAt: expiresAt.toISOString(),
  };

  const emailResult = await sendVerificationEmail({
    email: cleanEmail,
    name: cleanName,
    code: verificationCode,
    baseUrl,
  });

  return res.status(existingMem ? 200 : 201).json({
    success: true,
    requiresVerification: true,
    email: cleanEmail,
    emailSent: emailResult.sent,
    message: emailResult.sent
      ? 'Wysłaliśmy 6-cyfrowy kod weryfikacyjny na Twój adres e-mail.'
      : 'Konto utworzone. Skontaktuj się z administratorem lub sprawdź logi serwera, aby uzyskać kod weryfikacyjny.',
  });
});

async function handleVerifyEmail(email, code) {
  const cleanEmail = (email || '').trim().toLowerCase();
  const cleanCode = (code || '').trim();

  if (!isValidEmail(cleanEmail) || !cleanCode) {
    return { status: 400, body: { error: 'Podaj adres e-mail oraz kod weryfikacyjny.' } };
  }

  if (pool) {
    try {
      const { rows } = await pool.query(
        `SELECT id, email, name, city, bio, avatar_url, rating, completed_exchanges,
                is_admin, is_blocked, is_verified, verification_code, verification_expires_at,
                created_at, raw_json
         FROM users WHERE LOWER(email) = $1 LIMIT 1`,
        [cleanEmail]
      );
      if (rows.length === 0) {
        return { status: 404, body: { error: 'Nie znaleziono konta dla tego adresu e-mail.' } };
      }

      const row = rows[0];
      const isSuperAdminEmail = checkIsSuperAdminEmail(cleanEmail);
      if (row.is_blocked && !isSuperAdminEmail) {
        return { status: 403, body: { error: 'Konto zostało zablokowane przez administratora.' } };
      }

      if (!row.is_verified) {
        if (!row.verification_code || row.verification_code !== cleanCode) {
          return { status: 400, body: { error: 'Nieprawidłowy kod weryfikacyjny.' } };
        }
        if (row.verification_expires_at && new Date(row.verification_expires_at) < new Date()) {
          return {
            status: 400,
            body: { error: 'Kod weryfikacyjny wygasł. Wyślij nowy kod.', code: 'CODE_EXPIRED' },
          };
        }
      }

      const baseJson = row.raw_json || {
        id: row.id,
        name: row.name,
        email: row.email,
        city: row.city,
        bio: row.bio,
        avatarUrl: row.avatar_url,
        createdAt: new Date(row.created_at).toISOString(),
        rating: Number(row.rating || 5.0),
        completedExchanges: Number(row.completed_exchanges || 0),
      };
      const verifiedUser = sanitizeUserProfile({
        ...baseJson,
        isAdmin: isSuperAdminEmail || !!row.is_admin || !!baseJson.isAdmin,
        isBlocked: isSuperAdminEmail ? false : !!row.is_blocked,
        isVerified: true,
      });

      await pool.query(
        `UPDATE users
         SET is_verified = true,
             verification_code = NULL,
             verification_expires_at = NULL,
             raw_json = $1,
             updated_at = NOW()
         WHERE LOWER(email) = $2`,
        [JSON.stringify(verifiedUser), cleanEmail]
      );

      const token = signAuthToken(verifiedUser);
      return { status: 200, body: { success: true, user: verifiedUser, token } };
    } catch (err) {
      console.error('Error verifying user in DB:', err.message);
      return { status: 500, body: { error: 'Błąd serwera podczas weryfikacji.' } };
    }
  }

  const user = inMemoryUsers[cleanEmail];
  if (!user) {
    return { status: 404, body: { error: 'Nie znaleziono konta dla tego adresu e-mail.' } };
  }
  const isSuperAdminEmail = checkIsSuperAdminEmail(cleanEmail);
  if (user.isBlocked && !isSuperAdminEmail) {
    return { status: 403, body: { error: 'Konto zostało zablokowane przez administratora.' } };
  }
  if (!user.isVerified) {
    if (!user.verificationCode || user.verificationCode !== cleanCode) {
      return { status: 400, body: { error: 'Nieprawidłowy kod weryfikacyjny.' } };
    }
    if (user.verificationExpiresAt && new Date(user.verificationExpiresAt) < new Date()) {
      return {
        status: 400,
        body: { error: 'Kod weryfikacyjny wygasł. Wyślij nowy kod.', code: 'CODE_EXPIRED' },
      };
    }
  }

  user.isVerified = true;
  user.verificationCode = null;
  user.verificationExpiresAt = null;
  const safeVerifiedUser = sanitizeUserProfile(user);
  const token = signAuthToken(safeVerifiedUser);
  return { status: 200, body: { success: true, user: safeVerifiedUser, token } };
}

// POST /api/auth/verify
app.post('/api/auth/verify', authRateLimiter, async (req, res) => {
  const { email, code } = req.body || {};
  const result = await handleVerifyEmail(email, code);
  res.status(result.status).json(result.body);
});

// GET /api/auth/verify (clickable link from email)
app.get('/api/auth/verify', async (req, res) => {
  const { email, code } = req.query || {};
  const result = await handleVerifyEmail(email, code);
  res.type('text/html');
  if (result.status === 200) {
    return res.status(200).send(`
      <!doctype html>
      <html lang="pl">
      <head><meta charset="utf-8"><title>Czytella – E-mail zweryfikowany</title></head>
      <body style="margin: 0; background-color: #F7F7F8; font-family: 'Helvetica Neue', Inter, Arial, sans-serif; color: #0A0A0B; padding: 48px 16px;">
        <div style="max-width: 520px; margin: 0 auto; background-color: #FFFFFF; border: 1px solid #E2E2E6; border-top: 4px solid #E4002B; border-radius: 0; padding: 32px 28px; text-align: left;">
          <div style="font-size: 11px; font-weight: 700; letter-spacing: 0.8px; text-transform: uppercase; color: #E4002B; margin-bottom: 12px;">CZYTELLA • WERYFIKACJA</div>
          <h2 style="margin: 0 0 12px; font-size: 22px; font-weight: 800; color: #0A0A0B;">Adres e-mail zweryfikowany!</h2>
          <p style="margin: 0; font-size: 14px; line-height: 1.55; color: #52525B;">Twoje konto czytelnika w Czytelli jest już aktywne. Możesz wrócić do aplikacji i zalogować się.</p>
        </div>
      </body>
      </html>
    `);
  }
  return res.status(result.status).send(`
    <!doctype html>
    <html lang="pl">
    <head><meta charset="utf-8"><title>Czytella – Błąd weryfikacji</title></head>
    <body style="margin: 0; background-color: #F7F7F8; font-family: 'Helvetica Neue', Inter, Arial, sans-serif; color: #0A0A0B; padding: 48px 16px;">
      <div style="max-width: 520px; margin: 0 auto; background-color: #FFFFFF; border: 1px solid #E2E2E6; border-top: 4px solid #E4002B; border-radius: 0; padding: 32px 28px; text-align: left;">
        <div style="font-size: 11px; font-weight: 700; letter-spacing: 0.8px; text-transform: uppercase; color: #E4002B; margin-bottom: 12px;">CZYTELLA • BŁĄD</div>
        <h2 style="margin: 0 0 12px; font-size: 22px; font-weight: 800; color: #E4002B;">Nie udało się zweryfikować konta</h2>
        <p style="margin: 0; font-size: 14px; line-height: 1.55; color: #52525B;">${result.body.error || 'Wystąpił błąd.'}</p>
      </div>
    </body>
    </html>
  `);
});

// POST /api/auth/resend-code
app.post('/api/auth/resend-code', authRateLimiter, async (req, res) => {
  const cleanEmail = ((req.body && req.body.email) || '').trim().toLowerCase();
  if (!isValidEmail(cleanEmail)) {
    return res.status(400).json({ error: 'Podaj poprawny adres e-mail.' });
  }

  const verificationCode = generateVerificationCode();
  const expiresAt = getVerificationExpiry();
  const baseUrl = `${req.protocol}://${req.get('host')}`;

  if (pool) {
    try {
      const { rows } = await pool.query(
        'SELECT name, is_verified FROM users WHERE LOWER(email) = $1 LIMIT 1',
        [cleanEmail]
      );
      if (rows.length === 0) {
        return res.status(404).json({ error: 'Nie znaleziono konta dla tego adresu e-mail.' });
      }
      if (rows[0].is_verified) {
        return res.status(400).json({ error: 'To konto jest już zweryfikowane. Możesz się zalogować.' });
      }

      await pool.query(
        'UPDATE users SET verification_code = $1, verification_expires_at = $2, updated_at = NOW() WHERE LOWER(email) = $3',
        [verificationCode, expiresAt, cleanEmail]
      );

      const emailResult = await sendVerificationEmail({
        email: cleanEmail,
        name: rows[0].name,
        code: verificationCode,
        baseUrl,
      });

      return res.json({
        success: true,
        emailSent: emailResult.sent,
        message: emailResult.sent
          ? 'Wysłaliśmy nowy kod weryfikacyjny na Twój adres e-mail.'
          : 'Wygenerowano nowy kod weryfikacyjny (sprawdź logi serwera).',
      });
    } catch (err) {
      console.error('Error resending verification code:', err.message);
      return res.status(500).json({ error: 'Błąd serwera podczas wysyłania kodu.' });
    }
  }

  const user = inMemoryUsers[cleanEmail];
  if (!user) {
    return res.status(404).json({ error: 'Nie znaleziono konta dla tego adresu e-mail.' });
  }
  if (user.isVerified) {
    return res.status(400).json({ error: 'To konto jest już zweryfikowane. Możesz się zalogować.' });
  }
  user.verificationCode = verificationCode;
  user.verificationExpiresAt = expiresAt.toISOString();

  const emailResult = await sendVerificationEmail({
    email: cleanEmail,
    name: user.name,
    code: verificationCode,
    baseUrl,
  });

  return res.json({
    success: true,
    emailSent: emailResult.sent,
    message: emailResult.sent
      ? 'Wysłaliśmy nowy kod weryfikacyjny na Twój adres e-mail.'
      : 'Wygenerowano nowy kod weryfikacyjny (sprawdź logi serwera).',
  });
});

// Helper to record login attempts in DB or in-memory
async function recordLoginHistory({ userId, email, req, status = 'success' }) {
  const cleanEmail = String(email || '').trim().toLowerCase();
  if (!cleanEmail) return;
  const id = `lh_${Date.now()}_${Math.random().toString(36).slice(2, 8)}`;
  const ipAddress = extractClientIp(req);
  const userAgent = String((req && req.headers && req.headers['user-agent']) || '').slice(0, 500);
  const deviceLabel = parseDeviceLabel(userAgent);
  const createdAt = new Date().toISOString();

  if (pool) {
    try {
      await pool.query(
        `INSERT INTO login_history (id, user_id, user_email, ip_address, user_agent, device_label, status)
         VALUES ($1, $2, $3, $4, $5, $6, $7)`,
        [id, String(userId || ''), cleanEmail, ipAddress, userAgent, deviceLabel, status]
      );
    } catch (err) {
      console.error('Error recording login history:', err.message);
    }
    return;
  }

  inMemoryLoginHistory.unshift({
    id,
    userId: String(userId || ''),
    email: cleanEmail,
    ipAddress,
    userAgent,
    deviceLabel,
    status,
    createdAt,
  });
  if (inMemoryLoginHistory.length > 500) {
    inMemoryLoginHistory.length = 500;
  }
}

// POST /api/auth/login
app.post('/api/auth/login', authRateLimiter, async (req, res) => {
  const { email, password, totpCode } = req.body || {};
  const cleanEmail = (email || '').trim().toLowerCase();

  if (!isValidEmail(cleanEmail) || !password) {
    return res.status(400).json({ error: 'Podaj adres e-mail i hasło.' });
  }

  const isSuperAdminEmail = checkIsSuperAdminEmail(cleanEmail);

  if (pool) {
    try {
      const { rows } = await pool.query(
        `SELECT id, email, name, city, bio, avatar_url, rating, completed_exchanges,
                is_admin, is_blocked, is_verified, password_hash,
                two_factor_enabled, two_factor_secret, created_at, raw_json
         FROM users WHERE LOWER(email) = $1 LIMIT 1`,
        [cleanEmail]
      );
      if (rows.length === 0) {
        return res.status(401).json({ error: 'Nieprawidłowy adres e-mail lub hasło.' });
      }

      const row = rows[0];
      if (!row.password_hash || !verifyPassword(password, row.password_hash)) {
        await recordLoginHistory({ userId: row.id, email: cleanEmail, req, status: 'failed' });
        return res.status(401).json({ error: 'Nieprawidłowy adres e-mail lub hasło.' });
      }

      if (row.is_blocked && !isSuperAdminEmail) {
        return res.status(403).json({
          error: 'Twoje konto zostało zablokowane przez administratora.',
          code: 'ACCOUNT_BLOCKED',
        });
      }

      if (!row.is_verified) {
        return res.status(403).json({
          error: 'Konto nie zostało jeszcze zweryfikowane. Wpisz kod z wiadomości e-mail.',
          code: 'EMAIL_NOT_VERIFIED',
          email: cleanEmail,
        });
      }

      if (row.two_factor_enabled && row.two_factor_secret) {
        const cleanTotp = String(totpCode || '').trim();
        if (!cleanTotp) {
          return res.status(403).json({
            error: 'Wpisz 6-cyfrowy kod z aplikacji Google Authenticator.',
            code: 'TWO_FACTOR_REQUIRED',
            requiresTwoFactor: true,
            email: cleanEmail,
          });
        }
        if (!verifyTotpCode(row.two_factor_secret, cleanTotp)) {
          await recordLoginHistory({ userId: row.id, email: cleanEmail, req, status: 'failed' });
          return res.status(401).json({
            error: 'Nieprawidłowy kod z Google Authenticator.',
            code: 'INVALID_TOTP_CODE',
          });
        }
      }

      const baseJson = row.raw_json || {
        id: row.id,
        name: row.name,
        email: row.email,
        city: row.city,
        bio: row.bio,
        avatarUrl: row.avatar_url,
        createdAt: new Date(row.created_at).toISOString(),
        rating: Number(row.rating || 5.0),
        completedExchanges: Number(row.completed_exchanges || 0),
      };
      const userJson = sanitizeUserProfile({
        ...baseJson,
        isAdmin: isSuperAdminEmail || !!row.is_admin || !!baseJson.isAdmin,
        isBlocked: isSuperAdminEmail ? false : !!row.is_blocked,
        isVerified: true,
        twoFactorEnabled: !!row.two_factor_enabled,
      });

      await recordLoginHistory({ userId: row.id, email: cleanEmail, req, status: 'success' });

      const token = signAuthToken(userJson);
      return res.json({ success: true, user: userJson, token });
    } catch (err) {
      console.error('Error logging in user:', err.message);
      return res.status(500).json({ error: 'Błąd serwera podczas logowania.' });
    }
  }

  const user = inMemoryUsers[cleanEmail];
  if (!user || !user.passwordHash || !verifyPassword(password, user.passwordHash)) {
    if (user) {
      await recordLoginHistory({ userId: user.id, email: cleanEmail, req, status: 'failed' });
    }
    return res.status(401).json({ error: 'Nieprawidłowy adres e-mail lub hasło.' });
  }
  if (user.isBlocked && !isSuperAdminEmail) {
    return res.status(403).json({
      error: 'Twoje konto zostało zablokowane przez administratora.',
      code: 'ACCOUNT_BLOCKED',
    });
  }
  if (!user.isVerified) {
    return res.status(403).json({
      error: 'Konto nie zostało jeszcze zweryfikowane. Wpisz kod z wiadomości e-mail.',
      code: 'EMAIL_NOT_VERIFIED',
      email: cleanEmail,
    });
  }

  if (user.twoFactorEnabled && user.twoFactorSecret) {
    const cleanTotp = String(totpCode || '').trim();
    if (!cleanTotp) {
      return res.status(403).json({
        error: 'Wpisz 6-cyfrowy kod z aplikacji Google Authenticator.',
        code: 'TWO_FACTOR_REQUIRED',
        requiresTwoFactor: true,
        email: cleanEmail,
      });
    }
    if (!verifyTotpCode(user.twoFactorSecret, cleanTotp)) {
      await recordLoginHistory({ userId: user.id, email: cleanEmail, req, status: 'failed' });
      return res.status(401).json({
        error: 'Nieprawidłowy kod z Google Authenticator.',
        code: 'INVALID_TOTP_CODE',
      });
    }
  }

  await recordLoginHistory({ userId: user.id, email: cleanEmail, req, status: 'success' });

  const loggedInUser = sanitizeUserProfile({
    ...user,
    isAdmin: isSuperAdminEmail || !!user.isAdmin,
    isBlocked: isSuperAdminEmail ? false : !!user.isBlocked,
    isVerified: true,
    twoFactorEnabled: !!user.twoFactorEnabled,
  });
  return res.json({
    success: true,
    user: loggedInUser,
    token: signAuthToken(loggedInUser),
  });
});

// POST /api/auth/forgot-password
app.post('/api/auth/forgot-password', authRateLimiter, async (req, res) => {
  const cleanEmail = ((req.body && req.body.email) || '').trim().toLowerCase();
  if (!isValidEmail(cleanEmail)) {
    return res.status(400).json({ error: 'Podaj poprawny adres e-mail.' });
  }

  const verificationCode = generateVerificationCode();
  const expiresAt = getVerificationExpiry();
  const isSuperAdminEmail = checkIsSuperAdminEmail(cleanEmail);

  if (pool) {
    try {
      const { rows } = await pool.query(
        'SELECT name, is_blocked FROM users WHERE LOWER(email) = $1 LIMIT 1',
        [cleanEmail]
      );
      if (rows.length === 0) {
        return res.status(404).json({ error: 'Nie znaleziono konta dla tego adresu e-mail.' });
      }
      if (rows[0].is_blocked && !isSuperAdminEmail) {
        return res.status(403).json({
          error: 'Twoje konto zostało zablokowane przez administratora.',
          code: 'ACCOUNT_BLOCKED',
        });
      }

      await pool.query(
        'UPDATE users SET verification_code = $1, verification_expires_at = $2, updated_at = NOW() WHERE LOWER(email) = $3',
        [verificationCode, expiresAt, cleanEmail]
      );

      const emailResult = await sendPasswordResetEmail({
        email: cleanEmail,
        name: rows[0].name,
        code: verificationCode,
      });

      return res.json({
        success: true,
        email: cleanEmail,
        emailSent: emailResult.sent,
        message: emailResult.sent
          ? 'Wysłaliśmy 6-cyfrowy kod do zmiany hasła na Twój adres e-mail.'
          : 'Wygenerowano kod do zmiany hasła (sprawdź logi serwera).',
      });
    } catch (err) {
      console.error('Error requesting password reset:', err.message);
      return res.status(500).json({ error: 'Błąd serwera podczas generowania kodu.' });
    }
  }

  const user = inMemoryUsers[cleanEmail];
  if (!user) {
    return res.status(404).json({ error: 'Nie znaleziono konta dla tego adresu e-mail.' });
  }
  if (user.isBlocked && !isSuperAdminEmail) {
    return res.status(403).json({
      error: 'Twoje konto zostało zablokowane przez administratora.',
      code: 'ACCOUNT_BLOCKED',
    });
  }

  user.verificationCode = verificationCode;
  user.verificationExpiresAt = expiresAt.toISOString();

  const emailResult = await sendPasswordResetEmail({
    email: cleanEmail,
    name: user.name,
    code: verificationCode,
  });

  return res.json({
    success: true,
    email: cleanEmail,
    emailSent: emailResult.sent,
    message: emailResult.sent
      ? 'Wysłaliśmy 6-cyfrowy kod do zmiany hasła na Twój adres e-mail.'
      : 'Wygenerowano kod do zmiany hasła (sprawdź logi serwera).',
  });
});

// POST /api/auth/reset-password
app.post('/api/auth/reset-password', authRateLimiter, async (req, res) => {
  const { email, code, newPassword } = req.body || {};
  const cleanEmail = (email || '').trim().toLowerCase();
  const cleanCode = (code || '').trim();

  if (!isValidEmail(cleanEmail) || !cleanCode) {
    return res.status(400).json({ error: 'Podaj adres e-mail i kod weryfikacyjny.' });
  }
  if (!newPassword || String(newPassword).length < 6) {
    return res.status(400).json({ error: 'Nowe hasło musi mieć minimum 6 znaków.' });
  }

  const passwordHash = hashPassword(newPassword);
  const isSuperAdminEmail = checkIsSuperAdminEmail(cleanEmail);

  if (pool) {
    try {
      const { rows } = await pool.query(
        `SELECT id, email, name, city, bio, avatar_url, rating, completed_exchanges,
                is_admin, is_blocked, verification_code, verification_expires_at,
                created_at, raw_json
         FROM users WHERE LOWER(email) = $1 LIMIT 1`,
        [cleanEmail]
      );
      if (rows.length === 0) {
        return res.status(404).json({ error: 'Nie znaleziono konta dla tego adresu e-mail.' });
      }

      const row = rows[0];
      if (row.is_blocked && !isSuperAdminEmail) {
        return res.status(403).json({
          error: 'Twoje konto zostało zablokowane przez administratora.',
          code: 'ACCOUNT_BLOCKED',
        });
      }
      if (!row.verification_code || row.verification_code !== cleanCode) {
        return res.status(400).json({ error: 'Nieprawidłowy kod weryfikacyjny.' });
      }
      if (row.verification_expires_at && new Date(row.verification_expires_at) < new Date()) {
        return res.status(400).json({
          error: 'Kod wygasł. Wyślij nowy kod.',
          code: 'CODE_EXPIRED',
        });
      }

      const baseJson = row.raw_json || {
        id: row.id,
        name: row.name,
        email: row.email,
        city: row.city,
        bio: row.bio,
        avatarUrl: row.avatar_url,
        createdAt: new Date(row.created_at).toISOString(),
        rating: Number(row.rating || 5.0),
        completedExchanges: Number(row.completed_exchanges || 0),
      };
      const updatedUser = sanitizeUserProfile({
        ...baseJson,
        isAdmin: isSuperAdminEmail || !!row.is_admin || !!baseJson.isAdmin,
        isBlocked: isSuperAdminEmail ? false : !!row.is_blocked,
        isVerified: true,
      });

      await pool.query(
        `UPDATE users
         SET password_hash = $1,
             is_verified = true,
             verification_code = NULL,
             verification_expires_at = NULL,
             raw_json = $2,
             updated_at = NOW()
         WHERE LOWER(email) = $3`,
        [passwordHash, JSON.stringify(updatedUser), cleanEmail]
      );

      return res.json({ success: true, user: updatedUser });
    } catch (err) {
      console.error('Error resetting password:', err.message);
      return res.status(500).json({ error: 'Błąd serwera podczas zmiany hasła.' });
    }
  }

  const user = inMemoryUsers[cleanEmail];
  if (!user) {
    return res.status(404).json({ error: 'Nie znaleziono konta dla tego adresu e-mail.' });
  }
  if (user.isBlocked && !isSuperAdminEmail) {
    return res.status(403).json({
      error: 'Twoje konto zostało zablokowane przez administratora.',
      code: 'ACCOUNT_BLOCKED',
    });
  }
  if (!user.verificationCode || user.verificationCode !== cleanCode) {
    return res.status(400).json({ error: 'Nieprawidłowy kod weryfikacyjny.' });
  }
  if (user.verificationExpiresAt && new Date(user.verificationExpiresAt) < new Date()) {
    return res.status(400).json({
      error: 'Kod wygasł. Wyślij nowy kod.',
      code: 'CODE_EXPIRED',
    });
  }

  user.passwordHash = passwordHash;
  user.isVerified = true;
  user.verificationCode = null;
  user.verificationExpiresAt = null;

  return res.json({
    success: true,
    user: sanitizeUserProfile({
      ...user,
      isAdmin: isSuperAdminEmail || !!user.isAdmin,
      isBlocked: isSuperAdminEmail ? false : !!user.isBlocked,
      isVerified: true,
    }),
  });
});

// POST /api/auth/change-password
app.post('/api/auth/change-password', requireAuth(), accountSecurityRateLimiter, async (req, res) => {
  const { email, currentPassword, newPassword } = req.body || {};
  const cleanEmail = (email || '').trim().toLowerCase();

  if (!isValidEmail(cleanEmail)) {
    return res.status(400).json({ error: 'Podaj poprawny adres e-mail.' });
  }
  const validation = validatePasswordChangeInput({ currentPassword, newPassword });
  if (!validation.valid) {
    return res.status(400).json({ error: validation.error });
  }

  const newHash = hashPassword(newPassword);
  const isSuperAdminEmail = checkIsSuperAdminEmail(cleanEmail);

  if (pool) {
    try {
      const { rows } = await pool.query(
        'SELECT id, password_hash, is_blocked FROM users WHERE LOWER(email) = $1 LIMIT 1',
        [cleanEmail]
      );
      if (rows.length === 0) {
        return res.status(404).json({ error: 'Nie znaleziono konta dla tego adresu e-mail.' });
      }
      const row = rows[0];
      if (row.is_blocked && !isSuperAdminEmail) {
        return res.status(403).json({
          error: 'Twoje konto zostało zablokowane przez administratora.',
          code: 'ACCOUNT_BLOCKED',
        });
      }
      if (!row.password_hash || !verifyPassword(currentPassword, row.password_hash)) {
        return res.status(401).json({ error: 'Nieprawidłowe obecne hasło.' });
      }

      await pool.query(
        'UPDATE users SET password_hash = $1, updated_at = NOW() WHERE LOWER(email) = $2',
        [newHash, cleanEmail]
      );

      return res.json({
        success: true,
        message: 'Hasło zostało pomyślnie zmienione.',
      });
    } catch (err) {
      console.error('Error changing password:', err.message);
      return res.status(500).json({ error: 'Błąd serwera podczas zmiany hasła.' });
    }
  }

  const user = inMemoryUsers[cleanEmail];
  if (!user) {
    return res.status(404).json({ error: 'Nie znaleziono konta dla tego adresu e-mail.' });
  }
  if (user.isBlocked && !isSuperAdminEmail) {
    return res.status(403).json({
      error: 'Twoje konto zostało zablokowane przez administratora.',
      code: 'ACCOUNT_BLOCKED',
    });
  }
  if (!user.passwordHash || !verifyPassword(currentPassword, user.passwordHash)) {
    return res.status(401).json({ error: 'Nieprawidłowe obecne hasło.' });
  }

  user.passwordHash = newHash;
  return res.json({
    success: true,
    message: 'Hasło zostało pomyślnie zmienione.',
  });
});

// POST /api/auth/2fa/setup
app.post('/api/auth/2fa/setup', requireAuth(), accountSecurityRateLimiter, async (req, res) => {
  const { email, password } = req.body || {};
  const cleanEmail = (email || '').trim().toLowerCase();

  if (!isValidEmail(cleanEmail) || !password) {
    return res.status(400).json({ error: 'Podaj adres e-mail i obecne hasło.' });
  }

  const secret = generateTotpSecret();
  const otpauthUrl = buildOtpAuthUri({ secret, email: cleanEmail, issuer: 'Czytella' });

  if (pool) {
    try {
      const { rows } = await pool.query(
        'SELECT id, password_hash, is_blocked FROM users WHERE LOWER(email) = $1 LIMIT 1',
        [cleanEmail]
      );
      if (rows.length === 0) {
        return res.status(404).json({ error: 'Nie znaleziono konta dla tego adresu e-mail.' });
      }
      const row = rows[0];
      if (row.is_blocked && !checkIsSuperAdminEmail(cleanEmail)) {
        return res.status(403).json({ error: 'Twoje konto zostało zablokowane przez administratora.' });
      }
      if (!row.password_hash || !verifyPassword(password, row.password_hash)) {
        return res.status(401).json({ error: 'Nieprawidłowe obecne hasło.' });
      }

      await pool.query(
        'UPDATE users SET two_factor_pending_secret = $1, updated_at = NOW() WHERE LOWER(email) = $2',
        [secret, cleanEmail]
      );
      const qrCodeDataUrl = await generateTotpQrDataUrl(otpauthUrl);
      return res.json({
        success: true,
        secret,
        otpauthUrl,
        qrCodeDataUrl,
      });
    } catch (err) {
      console.error('Error setting up 2FA:', err.message);
      return res.status(500).json({ error: 'Błąd serwera podczas konfiguracji 2FA.' });
    }
  }

  const user = inMemoryUsers[cleanEmail];
  if (!user) {
    return res.status(404).json({ error: 'Nie znaleziono konta dla tego adresu e-mail.' });
  }
  if (!user.passwordHash || !verifyPassword(password, user.passwordHash)) {
    return res.status(401).json({ error: 'Nieprawidłowe obecne hasło.' });
  }
  user.twoFactorPendingSecret = secret;
  const qrCodeDataUrl = await generateTotpQrDataUrl(otpauthUrl);
  return res.json({
    success: true,
    secret,
    otpauthUrl,
    qrCodeDataUrl,
  });
});

// POST /api/auth/2fa/enable
app.post('/api/auth/2fa/enable', requireAuth(), accountSecurityRateLimiter, async (req, res) => {
  const { email, code } = req.body || {};
  const cleanEmail = (email || '').trim().toLowerCase();
  const cleanCode = String(code || '').trim();

  if (!isValidEmail(cleanEmail) || !cleanCode) {
    return res.status(400).json({ error: 'Podaj adres e-mail oraz 6-cyfrowy kod z Google Authenticator.' });
  }

  const isSuperAdminEmail = checkIsSuperAdminEmail(cleanEmail);

  if (pool) {
    try {
      const { rows } = await pool.query(
        `SELECT id, email, name, city, bio, avatar_url, rating, completed_exchanges,
                is_admin, is_blocked, is_verified, two_factor_pending_secret, created_at, raw_json
         FROM users WHERE LOWER(email) = $1 LIMIT 1`,
        [cleanEmail]
      );
      if (rows.length === 0) {
        return res.status(404).json({ error: 'Nie znaleziono konta dla tego adresu e-mail.' });
      }
      const row = rows[0];
      if (!row.two_factor_pending_secret) {
        return res.status(400).json({ error: 'Rozpocznij konfigurację 2FA, aby wygenerować nowy klucz.' });
      }
      if (!verifyTotpCode(row.two_factor_pending_secret, cleanCode)) {
        return res.status(401).json({ error: 'Nieprawidłowy kod z Google Authenticator. Spróbuj ponownie.' });
      }

      const baseJson = row.raw_json || {
        id: row.id,
        name: row.name,
        email: row.email,
        city: row.city,
        bio: row.bio,
        avatarUrl: row.avatar_url,
        createdAt: new Date(row.created_at).toISOString(),
        rating: Number(row.rating || 5.0),
        completedExchanges: Number(row.completed_exchanges || 0),
      };
      const updatedRawJson = { ...baseJson, twoFactorEnabled: true };

      await pool.query(
        `UPDATE users
         SET two_factor_enabled = true,
             two_factor_secret = $1,
             two_factor_pending_secret = NULL,
             raw_json = $2,
             updated_at = NOW()
         WHERE LOWER(email) = $3`,
        [row.two_factor_pending_secret, JSON.stringify(updatedRawJson), cleanEmail]
      );

      const userJson = sanitizeUserProfile({
        ...updatedRawJson,
        isAdmin: isSuperAdminEmail || !!row.is_admin || !!updatedRawJson.isAdmin,
        isBlocked: isSuperAdminEmail ? false : !!row.is_blocked,
        isVerified: !!row.is_verified,
        twoFactorEnabled: true,
      });

      return res.json({
        success: true,
        message: 'Weryfikacja dwuetapowa (2FA) została włączona.',
        user: userJson,
      });
    } catch (err) {
      console.error('Error enabling 2FA:', err.message);
      return res.status(500).json({ error: 'Błąd serwera podczas aktywacji 2FA.' });
    }
  }

  const user = inMemoryUsers[cleanEmail];
  if (!user) {
    return res.status(404).json({ error: 'Nie znaleziono konta dla tego adresu e-mail.' });
  }
  if (!user.twoFactorPendingSecret) {
    return res.status(400).json({ error: 'Rozpocznij konfigurację 2FA, aby wygenerować nowy klucz.' });
  }
  if (!verifyTotpCode(user.twoFactorPendingSecret, cleanCode)) {
    return res.status(401).json({ error: 'Nieprawidłowy kod z Google Authenticator. Spróbuj ponownie.' });
  }

  user.twoFactorSecret = user.twoFactorPendingSecret;
  user.twoFactorPendingSecret = null;
  user.twoFactorEnabled = true;

  return res.json({
    success: true,
    message: 'Weryfikacja dwuetapowa (2FA) została włączona.',
    user: sanitizeUserProfile(user),
  });
});

// POST /api/auth/2fa/disable
app.post('/api/auth/2fa/disable', requireAuth(), accountSecurityRateLimiter, async (req, res) => {
  const { email, password, code } = req.body || {};
  const cleanEmail = (email || '').trim().toLowerCase();
  const cleanCode = String(code || '').trim();

  if (!isValidEmail(cleanEmail) || !password) {
    return res.status(400).json({ error: 'Podaj adres e-mail i obecne hasło.' });
  }

  const isSuperAdminEmail = checkIsSuperAdminEmail(cleanEmail);

  if (pool) {
    try {
      const { rows } = await pool.query(
        `SELECT id, email, name, city, bio, avatar_url, rating, completed_exchanges,
                is_admin, is_blocked, is_verified, password_hash,
                two_factor_enabled, two_factor_secret, created_at, raw_json
         FROM users WHERE LOWER(email) = $1 LIMIT 1`,
        [cleanEmail]
      );
      if (rows.length === 0) {
        return res.status(404).json({ error: 'Nie znaleziono konta dla tego adresu e-mail.' });
      }
      const row = rows[0];
      if (!row.password_hash || !verifyPassword(password, row.password_hash)) {
        return res.status(401).json({ error: 'Nieprawidłowe obecne hasło.' });
      }
      if (row.two_factor_enabled && row.two_factor_secret) {
        if (!cleanCode || !verifyTotpCode(row.two_factor_secret, cleanCode)) {
          return res.status(401).json({ error: 'Podaj poprawny 6-cyfrowy kod z Google Authenticator.' });
        }
      }

      const baseJson = row.raw_json || {
        id: row.id,
        name: row.name,
        email: row.email,
        city: row.city,
        bio: row.bio,
        avatarUrl: row.avatar_url,
        createdAt: new Date(row.created_at).toISOString(),
        rating: Number(row.rating || 5.0),
        completedExchanges: Number(row.completed_exchanges || 0),
      };
      const updatedRawJson = { ...baseJson, twoFactorEnabled: false };

      await pool.query(
        `UPDATE users
         SET two_factor_enabled = false,
             two_factor_secret = NULL,
             two_factor_pending_secret = NULL,
             raw_json = $1,
             updated_at = NOW()
         WHERE LOWER(email) = $2`,
        [JSON.stringify(updatedRawJson), cleanEmail]
      );

      const userJson = sanitizeUserProfile({
        ...updatedRawJson,
        isAdmin: isSuperAdminEmail || !!row.is_admin || !!updatedRawJson.isAdmin,
        isBlocked: isSuperAdminEmail ? false : !!row.is_blocked,
        isVerified: !!row.is_verified,
        twoFactorEnabled: false,
      });

      return res.json({
        success: true,
        message: 'Weryfikacja dwuetapowa (2FA) została wyłączona.',
        user: userJson,
      });
    } catch (err) {
      console.error('Error disabling 2FA:', err.message);
      return res.status(500).json({ error: 'Błąd serwera podczas wyłączania 2FA.' });
    }
  }

  const user = inMemoryUsers[cleanEmail];
  if (!user) {
    return res.status(404).json({ error: 'Nie znaleziono konta dla tego adresu e-mail.' });
  }
  if (!user.passwordHash || !verifyPassword(password, user.passwordHash)) {
    return res.status(401).json({ error: 'Nieprawidłowe obecne hasło.' });
  }
  if (user.twoFactorEnabled && user.twoFactorSecret) {
    if (!cleanCode || !verifyTotpCode(user.twoFactorSecret, cleanCode)) {
      return res.status(401).json({ error: 'Podaj poprawny 6-cyfrowy kod z Google Authenticator.' });
    }
  }

  user.twoFactorEnabled = false;
  user.twoFactorSecret = null;
  user.twoFactorPendingSecret = null;

  return res.json({
    success: true,
    message: 'Weryfikacja dwuetapowa (2FA) została wyłączona.',
    user: sanitizeUserProfile(user),
  });
});

// GET /api/auth/login-history
app.get('/api/auth/login-history', requireAuth(), async (req, res) => {
  const cleanEmail = String((req.query && req.query.email) || '').trim().toLowerCase();
  if (!isValidEmail(cleanEmail)) {
    return res.status(400).json({ error: 'Podaj poprawny adres e-mail.' });
  }
  if (!isOwnerOrAdmin(req, { email: cleanEmail })) {
    return res.status(403).json({ error: 'Brak uprawnień do historii logowania tego konta.', code: 'FORBIDDEN' });
  }
  const rawLimit = Number.parseInt(String((req.query && req.query.limit) || '20'), 10);
  const limit = Number.isFinite(rawLimit) ? Math.min(Math.max(rawLimit, 1), 50) : 20;

  if (pool) {
    try {
      const { rows } = await pool.query(
        `SELECT id, user_id, user_email, ip_address, user_agent, device_label, status, created_at
         FROM login_history
         WHERE LOWER(user_email) = $1
         ORDER BY created_at DESC
         LIMIT $2`,
        [cleanEmail, limit]
      );
      const history = rows.map((r) => ({
        id: r.id,
        userId: r.user_id,
        email: r.user_email,
        ipAddress: r.ip_address || 'Nieznane IP',
        userAgent: r.user_agent || '',
        deviceLabel: r.device_label || 'Nieznane urządzenie',
        status: r.status || 'success',
        createdAt: r.created_at ? new Date(r.created_at).toISOString() : new Date().toISOString(),
      }));
      return res.json({ success: true, history });
    } catch (err) {
      console.error('Error fetching login history:', err.message);
      return res.status(500).json({ error: 'Błąd serwera podczas pobierania historii logowania.' });
    }
  }

  const history = inMemoryLoginHistory
    .filter((entry) => entry.email === cleanEmail)
    .slice(0, limit);
  return res.json({ success: true, history });
});

// ── Users & Profiles API ───────────────────────────────────────────────────────

// GET /api/users/:email
app.get('/api/users/:email', async (req, res) => {
  const email = decodeURIComponent(req.params.email).toLowerCase().trim();
  const isSuperAdminEmail = checkIsSuperAdminEmail(email);

  if (pool) {
    try {
      const { rows } = await pool.query(
        'SELECT raw_json, is_blocked, is_admin, is_verified, two_factor_enabled FROM users WHERE LOWER(email) = $1 LIMIT 1',
        [email]
      );
      if (rows.length > 0 && rows[0].raw_json) {
        const userJson = sanitizeUserProfile(rows[0].raw_json);
        userJson.isBlocked = isSuperAdminEmail ? false : !!rows[0].is_blocked;
        userJson.isAdmin = isSuperAdminEmail || !!rows[0].is_admin || !!userJson.isAdmin;
        userJson.isVerified = !!rows[0].is_verified;
        userJson.twoFactorEnabled = !!rows[0].two_factor_enabled;
        return res.json(userJson);
      }
      return res.status(404).json({ error: 'User not found' });
    } catch (err) {
      console.error('Error fetching user from DB:', err.message);
      return res.status(500).json({ error: 'Database error fetching user' });
    }
  }
  const user = inMemoryUsers[email];
  if (user) {
    const safeUser = sanitizeUserProfile(user);
    safeUser.isAdmin = isSuperAdminEmail || !!user.isAdmin;
    safeUser.isBlocked = isSuperAdminEmail ? false : !!user.isBlocked;
    safeUser.isVerified = !!user.isVerified;
    return res.json(safeUser);
  }
  res.status(404).json({ error: 'User not found' });
});

// POST /api/users (upsert profile)
app.post('/api/users', requireAuth(), writeApiRateLimiter, async (req, res) => {
  const profile = req.body;
  if (!profile || !profile.email || !profile.name) {
    return res.status(400).json({ error: 'Missing required user profile fields (email, name)' });
  }
  if (!isOwnerOrAdmin(req, { userId: profile.id, email: profile.email })) {
    return res.status(403).json({
      error: 'Brak uprawnień do edycji cudzego profilu.',
      code: 'FORBIDDEN',
    });
  }

  const userModResult = moderatePayload(
    {
      name: profile.name,
      city: profile.city,
      bio: profile.bio,
    },
    { avatarUrl: profile.avatarUrl }
  );
  if (!userModResult.ok) {
    return res.status(400).json({
      error: userModResult.reason,
      code: 'CONTENT_MODERATION_BLOCKED',
      category: userModResult.category,
      field: userModResult.field,
    });
  }
  if (profile.avatarUrl) {
    const extImgCheck = await checkImageWithExternalApiIfConfigured(profile.avatarUrl);
    if (!extImgCheck.ok) {
      return res.status(400).json({
        error: extImgCheck.reason,
        code: 'CONTENT_MODERATION_BLOCKED',
        category: extImgCheck.category,
        field: 'avatarUrl',
      });
    }
  }

  const email = profile.email.toLowerCase().trim();
  const id = profile.id || `user_${Date.now()}`;
  const name = profile.name.trim();
  const previousName = profile.previousName ? profile.previousName.trim() : null;
  const city = (profile.city || 'Warszawa').trim();
  const bio = profile.bio ? profile.bio.trim() : null;
  const avatarUrl = profile.avatarUrl || null;
  const rating = profile.rating || 5.0;
  const completedExchanges = profile.completedExchanges || 0;
  const isSuperAdminEmail = checkIsSuperAdminEmail(email);
  const isAdmin = isSuperAdminEmail || (req.auth.isAdmin && !!profile.isAdmin);
  const isBlocked = isSuperAdminEmail ? false : (req.auth.isAdmin ? !!profile.isBlocked : false);

  const normalizedProfile = sanitizeUserProfile({
    ...profile,
    id,
    email,
    name,
    city,
    bio,
    avatarUrl,
    rating,
    completedExchanges,
    isAdmin,
    isBlocked,
    isVerified: false,
  });

  if (pool) {
    try {
      let oldName = previousName;
      let oldId = null;
      try {
        const existing = await pool.query(
          'SELECT id, name, is_admin, is_blocked, is_verified FROM users WHERE LOWER(email) = $1 LIMIT 1',
          [email]
        );
        if (existing.rows.length > 0) {
          if (!oldName) oldName = existing.rows[0].name;
          oldId = existing.rows[0].id;
          if (existing.rows[0].is_admin) normalizedProfile.isAdmin = true;
          if (existing.rows[0].is_blocked && !isSuperAdminEmail) normalizedProfile.isBlocked = true;
          normalizedProfile.isVerified = !!existing.rows[0].is_verified;
        }
      } catch (_) {}

      const query = `
        INSERT INTO users (
          id, email, name, city, bio, avatar_url, rating, completed_exchanges, is_admin, is_blocked, raw_json, updated_at
        ) VALUES (
          $1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, NOW()
        )
        ON CONFLICT (email) DO UPDATE SET
          name = EXCLUDED.name,
          city = EXCLUDED.city,
          bio = EXCLUDED.bio,
          avatar_url = EXCLUDED.avatar_url,
          rating = EXCLUDED.rating,
          completed_exchanges = EXCLUDED.completed_exchanges,
          is_admin = (users.is_admin OR EXCLUDED.is_admin),
          is_blocked = (CASE WHEN LOWER(users.email) = 'aucikkosmonaucik@gmail.com' THEN false ELSE EXCLUDED.is_blocked END),
          raw_json = EXCLUDED.raw_json,
          updated_at = NOW()
        RETURNING raw_json;
      `;
      const values = [
        id, email, name, city, bio, avatarUrl, rating, completedExchanges,
        normalizedProfile.isAdmin, normalizedProfile.isBlocked,
        JSON.stringify(normalizedProfile)
      ];
      const { rows } = await pool.query(query, values);

      // Sync seller name, city, and seller_id ONLY to existing listings owned by this user's ID
      try {
        await pool.query(
          `UPDATE listings
           SET seller_name = $1,
               city = $2,
               seller_id = $3,
               raw_json = jsonb_set(
                 jsonb_set(
                   jsonb_set(raw_json, '{sellerName}', to_jsonb($1::text)),
                   '{city}', to_jsonb($2::text)
                 ),
                 '{sellerId}', to_jsonb($3::text)
               )
           WHERE seller_id = $3
              OR ($4::text IS NOT NULL AND seller_id = $4);`,
          [name, city, id, oldId]
        );
        console.log(`✅ Synchronized listings seller details for user ${name} (id: ${id})`);
      } catch (listErr) {
        console.warn('Could not update listings seller name:', listErr.message);
      }

      return res.status(200).json(rows[0].raw_json || normalizedProfile);
    } catch (err) {
      console.error('Error saving user profile to DB:', err.message);
      return res.status(500).json({ error: 'Failed to save profile: ' + err.message });
    }
  }

  inMemoryUsers[email] = normalizedProfile;
  inMemoryListings = inMemoryListings.map(l => {
    if (l.sellerId === id || (oldId && l.sellerId === oldId)) {
      return {
        ...l,
        sellerName: name,
        city: city,
        sellerId: id,
      };
    }
    return l;
  });
  res.status(200).json(normalizedProfile);
});

// ── Admin API Endpoints ────────────────────────────────────────────────────────

// GET /api/admin/stats
app.get('/api/admin/stats', requireAdmin, async (req, res) => {
  if (pool) {
    try {
      const listingsRes = await pool.query(`
        SELECT
          COUNT(*) as count,
          COUNT(*) FILTER (WHERE type = 'sale') as sale_count,
          COUNT(*) FILTER (WHERE type = 'exchange') as exchange_count,
          COUNT(*) FILTER (WHERE type = 'both') as both_count
        FROM listings
      `);
      const usersRes = await pool.query(`
        SELECT
          COUNT(*) as count,
          COUNT(*) FILTER (WHERE is_blocked = true) as blocked,
          COUNT(*) FILTER (WHERE is_blocked = false) as active,
          COUNT(*) FILTER (WHERE is_verified = true) as verified,
          COUNT(*) FILTER (WHERE created_at >= NOW() - INTERVAL '7 days') as new_7d
        FROM users
      `);
      const convsRes = await pool.query('SELECT COUNT(*) as count FROM conversations');
      const messagesRes = await pool.query('SELECT COUNT(*) as count FROM messages');
      const notifRes = await pool.query('SELECT COUNT(*) as count FROM notifications');
      const citiesRes = await pool.query(`
        SELECT city, COUNT(*) as count
        FROM listings
        WHERE city IS NOT NULL AND TRIM(city) <> ''
        GROUP BY city
        ORDER BY count DESC
        LIMIT 5
      `);

      return res.json({
        totalListings: parseInt(listingsRes.rows[0].count, 10),
        totalUsers: parseInt(usersRes.rows[0].count, 10),
        activeUsers: parseInt(usersRes.rows[0].active || 0, 10),
        verifiedUsers: parseInt(usersRes.rows[0].verified || 0, 10),
        blockedUsers: parseInt(usersRes.rows[0].blocked || 0, 10),
        newUsersLast7Days: parseInt(usersRes.rows[0].new_7d || 0, 10),
        totalConversations: parseInt(convsRes.rows[0].count || 0, 10),
        totalMessages: parseInt(messagesRes.rows[0].count, 10),
        totalNotifications: parseInt(notifRes.rows[0].count || 0, 10),
        listingsByType: {
          sale: parseInt(listingsRes.rows[0].sale_count || 0, 10),
          exchange: parseInt(listingsRes.rows[0].exchange_count || 0, 10),
          both: parseInt(listingsRes.rows[0].both_count || 0, 10),
        },
        topCities: citiesRes.rows.map(r => ({
          city: r.city,
          count: parseInt(r.count, 10),
        })),
        dbConnected: true,
      });
    } catch (err) {
      console.error('Error fetching admin stats:', err.message);
      return res.status(500).json({ error: 'Failed to fetch admin stats' });
    }
  }

  const allUsers = Object.values(inMemoryUsers);
  const weekAgo = Date.now() - 7 * 24 * 60 * 60 * 1000;
  const cityCounts = {};
  for (const l of inMemoryListings) {
    if (l.city) {
      cityCounts[l.city] = (cityCounts[l.city] || 0) + 1;
    }
  }
  const topCities = Object.entries(cityCounts)
    .sort((a, b) => b[1] - a[1])
    .slice(0, 5)
    .map(([city, count]) => ({ city, count }));

  return res.json({
    totalListings: inMemoryListings.length,
    totalUsers: allUsers.length,
    activeUsers: allUsers.filter(u => !u.isBlocked).length,
    verifiedUsers: allUsers.filter(u => u.isVerified).length,
    blockedUsers: allUsers.filter(u => u.isBlocked).length,
    newUsersLast7Days: allUsers.filter(u => new Date(u.createdAt || 0).getTime() >= weekAgo).length,
    totalConversations: inMemoryConversations.length,
    totalMessages: inMemoryMessages.length,
    totalNotifications: inMemoryNotifications.length,
    listingsByType: {
      sale: inMemoryListings.filter(l => l.type === 'sale').length,
      exchange: inMemoryListings.filter(l => l.type === 'exchange').length,
      both: inMemoryListings.filter(l => l.type === 'both').length,
    },
    topCities,
    dbConnected: false,
  });
});

// GET /api/admin/users
app.get('/api/admin/users', requireAdmin, async (req, res) => {
  if (pool) {
    try {
      const { rows } = await pool.query(`
        SELECT 
          u.id, 
          u.email, 
          u.name, 
          u.city, 
          u.bio, 
          u.rating, 
          u.completed_exchanges,
          u.is_blocked,
          u.is_verified,
          (u.is_admin OR LOWER(u.email) IN ('aucikkosmonaucik@gmail.com', 'admin@czytella.pl')) as is_admin,
          u.created_at,
          (SELECT COUNT(*) FROM listings l WHERE l.seller_id = u.id OR l.seller_name = u.name) as listings_count
        FROM users u
        ORDER BY u.created_at DESC
      `);
      return res.json(rows.map(r => ({
        id: r.id,
        email: r.email,
        name: r.name,
        city: r.city,
        bio: r.bio,
        rating: Number(r.rating) || 5.0,
        completedExchanges: parseInt(r.completed_exchanges || 0, 10),
        isBlocked: !!r.is_blocked,
        isVerified: !!r.is_verified,
        isAdmin: !!r.is_admin,
        createdAt: r.created_at,
        listingsCount: parseInt(r.listings_count || 0, 10),
      })));
    } catch (err) {
      console.error('Error fetching admin users:', err.message);
      return res.status(500).json({ error: 'Failed to fetch admin users' });
    }
  }
  const users = Object.values(inMemoryUsers).map(u => ({
    id: u.id,
    email: u.email,
    name: u.name,
    city: u.city,
    bio: u.bio,
    rating: u.rating || 5.0,
    completedExchanges: u.completedExchanges || 0,
    isBlocked: !!u.isBlocked,
    isVerified: !!u.isVerified,
    isAdmin: checkIsSuperAdminEmail(u.email) || !!u.isAdmin,
    createdAt: u.createdAt || new Date().toISOString(),
    listingsCount: inMemoryListings.filter(l => l.sellerId === u.id || l.sellerName === u.name).length,
  }));
  return res.json(users);
});

// POST /api/admin/users/:email/toggle-block
app.post('/api/admin/users/:email/toggle-block', requireAdmin, async (req, res) => {
  const targetEmail = decodeURIComponent(req.params.email).toLowerCase().trim();
  if (checkIsSuperAdminEmail(targetEmail)) {
    return res.status(400).json({ error: 'Nie można zablokować głównego konta administratora.' });
  }

  if (pool) {
    try {
      const userRes = await pool.query('SELECT is_blocked, raw_json FROM users WHERE LOWER(email) = $1 LIMIT 1', [targetEmail]);
      if (userRes.rows.length === 0) {
        return res.status(404).json({ error: 'Użytkownik nie istnieje w bazie.' });
      }
      const currentBlocked = !!userRes.rows[0].is_blocked;
      const newStatus = !currentBlocked;

      await pool.query(`
        UPDATE users
        SET is_blocked = $1,
            raw_json = jsonb_set(COALESCE(raw_json, '{}'::jsonb), '{isBlocked}', to_jsonb($1::boolean)),
            updated_at = NOW()
        WHERE LOWER(email) = $2
      `, [newStatus, targetEmail]);

      return res.json({ success: true, email: targetEmail, isBlocked: newStatus });
    } catch (err) {
      console.error('Error toggling user block:', err.message);
      return res.status(500).json({ error: 'Błąd podczas zmiany statusu blokady' });
    }
  }

  if (inMemoryUsers[targetEmail]) {
    inMemoryUsers[targetEmail].isBlocked = !inMemoryUsers[targetEmail].isBlocked;
    return res.json({ success: true, email: targetEmail, isBlocked: inMemoryUsers[targetEmail].isBlocked });
  }
  return res.status(404).json({ error: 'Użytkownik nie istnieje.' });
});

// DELETE /api/admin/users/:email
app.delete('/api/admin/users/:email', requireAdmin, async (req, res) => {
  const targetEmail = decodeURIComponent(req.params.email).toLowerCase().trim();
  if (checkIsSuperAdminEmail(targetEmail)) {
    return res.status(400).json({ error: 'Nie można usunąć głównego konta administratora.' });
  }

  if (pool) {
    try {
      const userRes = await pool.query(
        'SELECT id, name FROM users WHERE LOWER(email) = $1 LIMIT 1',
        [targetEmail]
      );
      if (userRes.rows.length === 0) {
        return res.status(404).json({ error: 'Użytkownik nie istnieje w bazie.' });
      }
      const { id: userId, name: userName } = userRes.rows[0];

      await pool.query(
        'DELETE FROM listings WHERE seller_id = $1 OR LOWER(seller_name) = LOWER($2)',
        [userId, userName]
      );
      await pool.query('DELETE FROM listing_favorites WHERE user_id = $1', [userId]);
      await pool.query('DELETE FROM notification_reads WHERE LOWER(user_email) = $1', [targetEmail]);
      await pool.query('DELETE FROM notifications WHERE LOWER(target_email) = $1', [targetEmail]);
      await pool.query('DELETE FROM users WHERE LOWER(email) = $1', [targetEmail]);

      return res.json({
        success: true,
        email: targetEmail,
        message: 'Konto użytkownika oraz jego ogłoszenia zostały usunięte.',
      });
    } catch (err) {
      console.error('Error deleting user:', err.message);
      return res.status(500).json({ error: 'Błąd podczas usuwania konta użytkownika' });
    }
  }

  const user = inMemoryUsers[targetEmail];
  if (!user) {
    return res.status(404).json({ error: 'Użytkownik nie istnieje.' });
  }
  inMemoryListings = inMemoryListings.filter(
    l => l.sellerId !== user.id && (l.sellerName || '').toLowerCase() !== (user.name || '').toLowerCase()
  );
  delete inMemoryUsers[targetEmail];
  delete inMemoryNotificationReads[targetEmail];
  inMemoryNotifications = inMemoryNotifications.filter(
    n => (n.targetEmail || '').toLowerCase() !== targetEmail
  );
  return res.json({
    success: true,
    email: targetEmail,
    message: 'Konto użytkownika oraz jego ogłoszenia zostały usunięte.',
  });
});

// DELETE /api/admin/listings/:id
app.delete('/api/admin/listings/:id', requireAdmin, async (req, res) => {
  const { id } = req.params;
  if (pool) {
    try {
      await pool.query('DELETE FROM listings WHERE id = $1', [id]);
      return res.json({ success: true, id, message: 'Ogłoszenie zostało usunięte przez administratora.' });
    } catch (err) {
      console.error('Error admin deleting listing:', err.message);
      return res.status(500).json({ error: 'Błąd podczas usuwania ogłoszenia' });
    }
  }
  inMemoryListings = inMemoryListings.filter(l => l.id !== id);
  return res.json({ success: true, id, message: 'Ogłoszenie zostało usunięte przez administratora.' });
});

// ── Admin Moderation (Reviews & Book Discussion Comments) ───────────────────

// GET /api/admin/moderation
app.get('/api/admin/moderation', requireAdmin, async (req, res) => {
  try {
    if (pool) {
      const [reviewsRes, commentsRes] = await Promise.all([
        pool.query(
          `SELECT
             r.id, r.seller_id, u.name AS seller_name, u.email AS seller_email,
             r.reviewer_id, r.reviewer_name, r.reviewer_email,
             r.rating, r.comment, r.listing_id, r.created_at
           FROM seller_reviews r
           LEFT JOIN users u ON u.id = r.seller_id
           ORDER BY r.created_at DESC
           LIMIT 200`
        ),
        pool.query(
          `SELECT
             id, book_key, book_title, book_author, user_id, user_name, user_email,
             comment, parent_id, created_at
           FROM book_discussions
           ORDER BY created_at DESC
           LIMIT 200`
        ),
      ]);

      return res.json({
        reviews: reviewsRes.rows.map(r => ({
          id: r.id,
          sellerId: r.seller_id,
          sellerName: r.seller_name || r.seller_id,
          sellerEmail: r.seller_email || '',
          reviewerId: r.reviewer_id,
          reviewerName: r.reviewer_name,
          reviewerEmail: r.reviewer_email,
          rating: r.rating,
          comment: r.comment,
          listingId: r.listing_id,
          createdAt: r.created_at,
        })),
        comments: commentsRes.rows.map(c => ({
          id: c.id,
          bookKey: c.book_key,
          bookTitle: c.book_title,
          bookAuthor: c.book_author || '',
          userId: c.user_id,
          userName: c.user_name,
          userEmail: c.user_email || '',
          comment: c.comment,
          parentId: c.parent_id || null,
          createdAt: c.created_at,
        })),
      });
    }

    const reviews = [...inMemorySellerReviews]
      .sort((a, b) => new Date(b.createdAt) - new Date(a.createdAt))
      .slice(0, 200)
      .map(r => {
        const sellerUser = Object.values(inMemoryUsers).find(u => u.id === r.sellerId);
        return {
          id: r.id,
          sellerId: r.sellerId,
          sellerName: sellerUser?.name || r.sellerId,
          sellerEmail: sellerUser?.email || '',
          reviewerId: r.reviewerId,
          reviewerName: r.reviewerName,
          reviewerEmail: r.reviewerEmail || '',
          rating: r.rating,
          comment: r.comment,
          listingId: r.listingId || null,
          createdAt: r.createdAt,
        };
      });

    const comments = [...inMemoryBookDiscussions]
      .sort((a, b) => new Date(b.createdAt) - new Date(a.createdAt))
      .slice(0, 200)
      .map(c => ({
        id: c.id,
        bookKey: c.bookKey,
        bookTitle: c.bookTitle,
        bookAuthor: c.bookAuthor || '',
        userId: c.userId,
        userName: c.userName,
        userEmail: c.userEmail || '',
        comment: c.comment,
        parentId: c.parentId || null,
        createdAt: c.createdAt,
      }));

    return res.json({ reviews, comments });
  } catch (err) {
    console.error('Error fetching admin moderation items:', err.message);
    return res.status(500).json({ error: 'Nie udało się pobrać danych do moderacji.' });
  }
});

// DELETE /api/admin/moderation/reviews/:id
app.delete('/api/admin/moderation/reviews/:id', requireAdmin, async (req, res) => {
  const { id } = req.params;
  try {
    if (pool) {
      const delRes = await pool.query(
        'DELETE FROM seller_reviews WHERE id = $1 RETURNING seller_id',
        [id]
      );
      if (delRes.rows.length === 0) {
        return res.status(404).json({ error: 'Nie znaleziono recenzji.' });
      }
      const sellerId = delRes.rows[0].seller_id;
      const allRatingsRes = await pool.query(
        'SELECT rating FROM seller_reviews WHERE seller_id = $1',
        [sellerId]
      );
      const stats = computeSellerRatingStats(allRatingsRes.rows, 5.0);
      await pool.query(
        'UPDATE users SET rating = $1, updated_at = NOW() WHERE id = $2',
        [stats.averageRating, sellerId]
      );
      return res.json({ success: true, id });
    }

    const idx = inMemorySellerReviews.findIndex(r => r.id === id);
    if (idx === -1) {
      return res.status(404).json({ error: 'Nie znaleziono recenzji.' });
    }
    const sellerId = inMemorySellerReviews[idx].sellerId;
    inMemorySellerReviews.splice(idx, 1);
    const sellerReviews = inMemorySellerReviews.filter(r => r.sellerId === sellerId);
    const stats = computeSellerRatingStats(sellerReviews, 5.0);
    for (const emailKey of Object.keys(inMemoryUsers)) {
      if (inMemoryUsers[emailKey].id === sellerId) {
        inMemoryUsers[emailKey].rating = stats.averageRating;
      }
    }
    return res.json({ success: true, id });
  } catch (err) {
    console.error('Error admin deleting seller review:', err.message);
    return res.status(500).json({ error: 'Nie udało się usunąć recenzji.' });
  }
});

// DELETE /api/admin/moderation/comments/:id
app.delete('/api/admin/moderation/comments/:id', requireAdmin, async (req, res) => {
  const { id } = req.params;
  try {
    if (pool) {
      await pool.query(
        'DELETE FROM book_discussions WHERE id = $1 OR parent_id = $1',
        [id]
      );
      return res.json({ success: true, id });
    }
    inMemoryBookDiscussions = inMemoryBookDiscussions.filter(
      c => c.id !== id && c.parentId !== id
    );
    return res.json({ success: true, id });
  } catch (err) {
    console.error('Error admin deleting discussion comment:', err.message);
    return res.status(500).json({ error: 'Nie udało się usunąć komentarza.' });
  }
});

// ── Fraud & Irregularity Reports Endpoints ──────────────────────────────────

// POST /api/reports
app.post('/api/reports', requireAuth(), writeApiRateLimiter, async (req, res) => {
  const targetType = String(req.body?.targetType || 'other').trim();
  const targetId = String(req.body?.targetId || '').trim();
  const targetLabel = String(req.body?.targetLabel || '').trim();
  const reportedUserId = String(req.body?.reportedUserId || '').trim();
  const reportedUserName = String(req.body?.reportedUserName || '').trim();
  const reportedUserEmail = String(req.body?.reportedUserEmail || '').trim().toLowerCase();
  const reporterId = String(req.body?.reporterId || '').trim();
  const reporterName = String(req.body?.reporterName || 'Czytelnik').trim();
  const reporterEmail = String(req.body?.reporterEmail || '').trim().toLowerCase();
  const category = String(req.body?.category || 'fraud').trim();
  const description = String(req.body?.description || '').trim();

  if (!reporterId) {
    return res.status(401).json({ error: 'Zaloguj się, aby wysłać zgłoszenie.' });
  }
  if (!description || description.length < 5) {
    return res.status(400).json({ error: 'Opisz szczegółowo powód zgłoszenia (min. 5 znaków).' });
  }

  const id = `rep_${Date.now()}_${Math.random().toString(36).slice(2, 7)}`;
  const nowIso = new Date().toISOString();

  try {
    if (pool) {
      const { rows } = await pool.query(
        `INSERT INTO abuse_reports (
           id, target_type, target_id, target_label,
           reported_user_id, reported_user_name, reported_user_email,
           reporter_id, reporter_name, reporter_email,
           category, description, status, admin_note, resolved_by, created_at, updated_at
         ) VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,'pending','','',NOW(),NOW())
         RETURNING *`,
        [
          id,
          targetType.slice(0, 32),
          targetId.slice(0, 120),
          targetLabel.slice(0, 300),
          reportedUserId.slice(0, 64),
          reportedUserName.slice(0, 120),
          reportedUserEmail.slice(0, 180),
          reporterId.slice(0, 64),
          reporterName.slice(0, 120),
          reporterEmail.slice(0, 180),
          category.slice(0, 64),
          description.slice(0, 2000),
        ]
      );
      const r = rows[0];
      return res.status(201).json({
        report: {
          id: r.id,
          targetType: r.target_type,
          targetId: r.target_id,
          targetLabel: r.target_label,
          reportedUserId: r.reported_user_id,
          reportedUserName: r.reported_user_name,
          reportedUserEmail: r.reported_user_email,
          reporterId: r.reporter_id,
          reporterName: r.reporter_name,
          reporterEmail: r.reporter_email,
          category: r.category,
          description: r.description,
          status: r.status,
          adminNote: r.admin_note,
          resolvedBy: r.resolved_by,
          createdAt: r.created_at,
          updatedAt: r.updated_at,
        },
      });
    }

    const report = {
      id,
      targetType: targetType.slice(0, 32),
      targetId: targetId.slice(0, 120),
      targetLabel: targetLabel.slice(0, 300),
      reportedUserId: reportedUserId.slice(0, 64),
      reportedUserName: reportedUserName.slice(0, 120),
      reportedUserEmail: reportedUserEmail.slice(0, 180),
      reporterId: reporterId.slice(0, 64),
      reporterName: reporterName.slice(0, 120),
      reporterEmail: reporterEmail.slice(0, 180),
      category: category.slice(0, 64),
      description: description.slice(0, 2000),
      status: 'pending',
      adminNote: '',
      resolvedBy: '',
      createdAt: nowIso,
      updatedAt: nowIso,
    };
    inMemoryAbuseReports.unshift(report);
    return res.status(201).json({ report });
  } catch (err) {
    console.error('Error submitting abuse report:', err.message);
    return res.status(500).json({ error: 'Nie udało się zapisać zgłoszenia.' });
  }
});

// GET /api/admin/reports
app.get('/api/admin/reports', requireAdmin, async (req, res) => {
  try {
    if (pool) {
      const { rows } = await pool.query(
        `SELECT * FROM abuse_reports
         ORDER BY (status = 'pending') DESC, created_at DESC
         LIMIT 200`
      );
      return res.json({
        reports: rows.map(r => ({
          id: r.id,
          targetType: r.target_type,
          targetId: r.target_id,
          targetLabel: r.target_label,
          reportedUserId: r.reported_user_id,
          reportedUserName: r.reported_user_name,
          reportedUserEmail: r.reported_user_email,
          reporterId: r.reporter_id,
          reporterName: r.reporter_name,
          reporterEmail: r.reporter_email,
          category: r.category,
          description: r.description,
          status: r.status,
          adminNote: r.admin_note,
          resolvedBy: r.resolved_by,
          createdAt: r.created_at,
          updatedAt: r.updated_at,
        })),
      });
    }

    const sorted = [...inMemoryAbuseReports].sort((a, b) => {
      if (a.status === 'pending' && b.status !== 'pending') return -1;
      if (a.status !== 'pending' && b.status === 'pending') return 1;
      return new Date(b.createdAt) - new Date(a.createdAt);
    });
    return res.json({ reports: sorted.slice(0, 200) });
  } catch (err) {
    console.error('Error fetching admin reports:', err.message);
    return res.status(500).json({ error: 'Nie udało się pobrać zgłoszeń.' });
  }
});

// PATCH /api/admin/reports/:id
app.patch('/api/admin/reports/:id', requireAdmin, async (req, res) => {
  const { id } = req.params;
  const status = String(req.body?.status || '').trim();
  const adminNote = String(req.body?.adminNote || '').trim();
  const resolvedBy = String(req.body?.resolvedBy || '').trim();
  const allowedStatuses = new Set(['pending', 'reviewed', 'resolved', 'dismissed']);
  if (!allowedStatuses.has(status)) {
    return res.status(400).json({ error: 'Nieprawidłowy status zgłoszenia.' });
  }

  try {
    if (pool) {
      const { rows } = await pool.query(
        `UPDATE abuse_reports
         SET status = $1, admin_note = $2, resolved_by = $3, updated_at = NOW()
         WHERE id = $4
         RETURNING *`,
        [status, adminNote.slice(0, 1000), resolvedBy.slice(0, 180), id]
      );
      if (rows.length === 0) {
        return res.status(404).json({ error: 'Nie znaleziono zgłoszenia.' });
      }
      const r = rows[0];
      return res.json({
        report: {
          id: r.id,
          targetType: r.target_type,
          targetId: r.target_id,
          targetLabel: r.target_label,
          reportedUserId: r.reported_user_id,
          reportedUserName: r.reported_user_name,
          reportedUserEmail: r.reported_user_email,
          reporterId: r.reporter_id,
          reporterName: r.reporter_name,
          reporterEmail: r.reporter_email,
          category: r.category,
          description: r.description,
          status: r.status,
          adminNote: r.admin_note,
          resolvedBy: r.resolved_by,
          createdAt: r.created_at,
          updatedAt: r.updated_at,
        },
      });
    }

    const found = inMemoryAbuseReports.find(r => r.id === id);
    if (!found) {
      return res.status(404).json({ error: 'Nie znaleziono zgłoszenia.' });
    }
    found.status = status;
    found.adminNote = adminNote.slice(0, 1000);
    found.resolvedBy = resolvedBy.slice(0, 180);
    found.updatedAt = new Date().toISOString();
    return res.json({ report: found });
  } catch (err) {
    console.error('Error updating abuse report:', err.message);
    return res.status(500).json({ error: 'Nie udało się zaktualizować zgłoszenia.' });
  }
});

// ── Notifications API Endpoints ────────────────────────────────────────────────

// POST /api/admin/notifications (send to all users or specific user)
app.post('/api/admin/notifications', requireAdmin, async (req, res) => {
  const { targetEmail, title, message, type, senderEmail } = req.body || {};
  const cleanTitle = String(title || '').trim();
  const cleanMessage = String(message || '').trim();
  if (!cleanTitle || !cleanMessage) {
    return res.status(400).json({ error: 'Podaj tytuł i treść powiadomienia.' });
  }

  const rawTarget = String(targetEmail || '').trim().toLowerCase();
  const cleanTarget = !rawTarget || rawTarget === 'all' ? null : rawTarget;
  const allowedTypes = new Set(['info', 'warning', 'important', 'success']);
  const cleanType = allowedTypes.has(type) ? type : 'info';
  const cleanSender = String(senderEmail || 'admin@czytella.pl').trim().toLowerCase();
  const id = `notif_${Date.now()}_${Math.random().toString(36).slice(2, 7)}`;

  if (pool) {
    try {
      if (cleanTarget) {
        const userCheck = await pool.query(
          'SELECT id FROM users WHERE LOWER(email) = $1 LIMIT 1',
          [cleanTarget]
        );
        if (userCheck.rows.length === 0) {
          return res.status(404).json({ error: 'Nie znaleziono użytkownika o podanym adresie e-mail.' });
        }
      }

      const { rows } = await pool.query(
        `INSERT INTO notifications (id, target_email, title, message, type, sender_email)
         VALUES ($1, $2, $3, $4, $5, $6)
         RETURNING id, target_email, title, message, type, sender_email, created_at`,
        [id, cleanTarget, cleanTitle, cleanMessage, cleanType, cleanSender]
      );
      const r = rows[0];
      dispatchPushNotification({
        targetEmail: cleanTarget,
        title: cleanTitle,
        message: cleanMessage,
        type: cleanType,
        data: { notificationId: r.id },
      });
      return res.status(201).json({
        success: true,
        notification: {
          id: r.id,
          targetEmail: r.target_email,
          title: r.title,
          message: r.message,
          type: r.type,
          senderEmail: r.sender_email,
          createdAt: r.created_at,
          isRead: false,
        },
      });
    } catch (err) {
      console.error('Error creating notification:', err.message);
      return res.status(500).json({ error: 'Błąd podczas wysyłania powiadomienia' });
    }
  }

  if (cleanTarget && !inMemoryUsers[cleanTarget]) {
    return res.status(404).json({ error: 'Nie znaleziono użytkownika o podanym adresie e-mail.' });
  }
  const notif = {
    id,
    targetEmail: cleanTarget,
    title: cleanTitle,
    message: cleanMessage,
    type: cleanType,
    senderEmail: cleanSender,
    createdAt: new Date().toISOString(),
    isRead: false,
  };
  inMemoryNotifications.unshift(notif);
  dispatchPushNotification({
    targetEmail: cleanTarget,
    title: cleanTitle,
    message: cleanMessage,
    type: cleanType,
    data: { notificationId: id },
  });
  return res.status(201).json({ success: true, notification: notif });
});

// GET /api/admin/notifications (admin history)
app.get('/api/admin/notifications', requireAdmin, async (req, res) => {
  if (pool) {
    try {
      const { rows } = await pool.query(
        `SELECT id, target_email, title, message, type, sender_email, created_at
         FROM notifications
         ORDER BY created_at DESC
         LIMIT 100`
      );
      return res.json(rows.map(r => ({
        id: r.id,
        targetEmail: r.target_email,
        title: r.title,
        message: r.message,
        type: r.type,
        senderEmail: r.sender_email,
        createdAt: r.created_at,
      })));
    } catch (err) {
      console.error('Error fetching admin notifications:', err.message);
      return res.status(500).json({ error: 'Błąd podczas pobierania powiadomień' });
    }
  }
  return res.json(inMemoryNotifications.slice(0, 100));
});

// DELETE /api/admin/notifications/:id
app.delete('/api/admin/notifications/:id', requireAdmin, async (req, res) => {
  const { id } = req.params;
  if (pool) {
    try {
      await pool.query('DELETE FROM notification_reads WHERE notification_id = $1', [id]);
      await pool.query('DELETE FROM notifications WHERE id = $1', [id]);
      return res.json({ success: true, id });
    } catch (err) {
      console.error('Error deleting notification:', err.message);
      return res.status(500).json({ error: 'Błąd podczas usuwania powiadomienia' });
    }
  }
  inMemoryNotifications = inMemoryNotifications.filter(n => n.id !== id);
  return res.json({ success: true, id });
});

// GET /api/notifications?email=...
app.get('/api/notifications', requireAuth(), async (req, res) => {
  const cleanEmail = String(req.query.email || '').trim().toLowerCase();

  if (pool) {
    try {
      const { rows } = cleanEmail
        ? await pool.query(
            `SELECT n.id, n.target_email, n.title, n.message, n.type, n.sender_email, n.listing_id, n.created_at,
                    (nr.notification_id IS NOT NULL) as is_read
             FROM notifications n
             LEFT JOIN notification_reads nr
               ON nr.notification_id = n.id AND LOWER(nr.user_email) = $1
             WHERE n.target_email IS NULL OR LOWER(n.target_email) = $1
             ORDER BY n.created_at DESC
             LIMIT 50`,
            [cleanEmail]
          )
        : await pool.query(
            `SELECT id, target_email, title, message, type, sender_email, listing_id, created_at, false as is_read
             FROM notifications
             WHERE target_email IS NULL
             ORDER BY created_at DESC
             LIMIT 50`
          );

      return res.json(rows.map(r => ({
        id: r.id,
        targetEmail: r.target_email,
        title: r.title,
        message: r.message,
        type: r.type,
        senderEmail: r.sender_email,
        listingId: r.listing_id || null,
        createdAt: r.created_at,
        isRead: !!r.is_read,
      })));
    } catch (err) {
      console.error('Error fetching user notifications:', err.message);
      return res.status(500).json({ error: 'Błąd podczas pobierania powiadomień' });
    }
  }

  const readSet = cleanEmail ? (inMemoryNotificationReads[cleanEmail] || new Set()) : new Set();
  const list = inMemoryNotifications
    .filter(n => !n.targetEmail || (cleanEmail && n.targetEmail.toLowerCase() === cleanEmail))
    .slice(0, 50)
    .map(n => ({
      ...n,
      isRead: readSet.has(n.id),
    }));
  return res.json(list);
});

// POST /api/notifications/:id/read
app.post('/api/notifications/:id/read', requireAuth(), async (req, res) => {
  const { id } = req.params;
  const cleanEmail = String((req.body && req.body.email) || '').trim().toLowerCase();
  if (!cleanEmail) {
    return res.status(400).json({ error: 'Wymagany adres e-mail użytkownika.' });
  }

  if (pool) {
    try {
      await pool.query(
        `INSERT INTO notification_reads (notification_id, user_email)
         VALUES ($1, $2)
         ON CONFLICT (notification_id, user_email) DO NOTHING`,
        [id, cleanEmail]
      );
      return res.json({ success: true });
    } catch (err) {
      console.error('Error marking notification read:', err.message);
      return res.status(500).json({ error: 'Błąd podczas oznaczania powiadomienia' });
    }
  }

  if (!inMemoryNotificationReads[cleanEmail]) {
    inMemoryNotificationReads[cleanEmail] = new Set();
  }
  inMemoryNotificationReads[cleanEmail].add(id);
  return res.json({ success: true });
});

// POST /api/notifications/read-all
app.post('/api/notifications/read-all', requireAuth(), async (req, res) => {
  const cleanEmail = String((req.body && req.body.email) || '').trim().toLowerCase();
  if (!cleanEmail) {
    return res.status(400).json({ error: 'Wymagany adres e-mail użytkownika.' });
  }

  if (pool) {
    try {
      await pool.query(
        `INSERT INTO notification_reads (notification_id, user_email)
         SELECT id, $1
         FROM notifications
         WHERE target_email IS NULL OR LOWER(target_email) = $1
         ON CONFLICT (notification_id, user_email) DO NOTHING`,
        [cleanEmail]
      );
      return res.json({ success: true });
    } catch (err) {
      console.error('Error marking all notifications read:', err.message);
      return res.status(500).json({ error: 'Błąd podczas oznaczania powiadomień' });
    }
  }

  if (!inMemoryNotificationReads[cleanEmail]) {
    inMemoryNotificationReads[cleanEmail] = new Set();
  }
  for (const n of inMemoryNotifications) {
    if (!n.targetEmail || n.targetEmail.toLowerCase() === cleanEmail) {
      inMemoryNotificationReads[cleanEmail].add(n.id);
    }
  }
  return res.json({ success: true });
});

// ── Marketplace Orders & Delivery API Endpoints ────────────────────────────────

const DELIVERY_PROVIDERS = {
  inpost_paczkomat: { name: 'InPost Paczkomat 24/7', cost: 11.99, prefix: 'INP' },
  inpost_kurier: { name: 'InPost Kurier', cost: 15.99, prefix: 'INK' },
  odbior_osobisty: { name: 'Odbiór osobisty', cost: 0.00, prefix: 'ODB' },
};

// ── Push Notifications (FCM) ──────────────────────────────────────────────────

async function getDeviceTokensForEmail(targetEmail) {
  const cleanEmail = targetEmail ? String(targetEmail).trim().toLowerCase() : null;
  if (pool) {
    const query = cleanEmail
      ? {
          text: 'SELECT token FROM device_tokens WHERE LOWER(user_email) = $1',
          values: [cleanEmail],
        }
      : {
          text: 'SELECT token FROM device_tokens',
          values: [],
        };
    const { rows } = await pool.query(query.text, query.values);
    return rows.map((r) => r.token).filter(Boolean);
  }

  const tokens = [];
  for (const entry of inMemoryDeviceTokens.values()) {
    if (!cleanEmail || entry.userEmail === cleanEmail) {
      tokens.push(entry.token);
    }
  }
  return tokens;
}

async function removeDeviceTokens(tokens) {
  if (!Array.isArray(tokens) || tokens.length === 0) return;
  if (pool) {
    await pool.query('DELETE FROM device_tokens WHERE token = ANY($1::text[])', [tokens]);
    return;
  }
  for (const token of tokens) {
    inMemoryDeviceTokens.delete(token);
  }
}

async function dispatchPushNotification({
  targetEmail,
  title,
  message,
  type = 'info',
  data = {},
}) {
  if (!isPushConfigured()) return;
  try {
    const tokens = await getDeviceTokensForEmail(targetEmail);
    if (tokens.length === 0) return;
    await sendPushToTokens({
      tokens,
      title,
      body: message,
      data: { type, ...data },
      onInvalidTokens: removeDeviceTokens,
    });
  } catch (err) {
    console.error('Push dispatch error:', err.message);
  }
}

// POST /api/push/register
app.post('/api/push/register', requireAuth(), async (req, res) => {
  const { email, token, platform } = req.body || {};
  const cleanEmail = String(email || '').trim().toLowerCase();
  const cleanToken = String(token || '').trim();
  const cleanPlatform = String(platform || 'android').trim().toLowerCase().slice(0, 20) || 'android';

  if (!cleanEmail || !cleanToken) {
    return res.status(400).json({ error: 'Wymagane pola: email i token.' });
  }

  if (pool) {
    try {
      await pool.query(
        `INSERT INTO device_tokens (token, user_email, platform, updated_at)
         VALUES ($1, $2, $3, NOW())
         ON CONFLICT (token) DO UPDATE
           SET user_email = EXCLUDED.user_email,
               platform = EXCLUDED.platform,
               updated_at = NOW()`,
        [cleanToken, cleanEmail, cleanPlatform]
      );
      return res.json({ success: true });
    } catch (err) {
      console.error('Error registering push token:', err.message);
      return res.status(500).json({ error: 'Nie udało się zapisać tokenu powiadomień.' });
    }
  }

  inMemoryDeviceTokens.set(cleanToken, {
    token: cleanToken,
    userEmail: cleanEmail,
    platform: cleanPlatform,
    updatedAt: new Date().toISOString(),
  });
  return res.json({ success: true });
});

// POST /api/push/unregister
app.post('/api/push/unregister', requireAuth(), async (req, res) => {
  const { token, email } = req.body || {};
  const cleanToken = String(token || '').trim();
  const cleanEmail = String(email || '').trim().toLowerCase();

  if (!cleanToken) {
    return res.status(400).json({ error: 'Wymagane pole: token.' });
  }

  if (pool) {
    try {
      if (cleanEmail) {
        await pool.query(
          'DELETE FROM device_tokens WHERE token = $1 AND LOWER(user_email) = $2',
          [cleanToken, cleanEmail]
        );
      } else {
        await pool.query('DELETE FROM device_tokens WHERE token = $1', [cleanToken]);
      }
      return res.json({ success: true });
    } catch (err) {
      console.error('Error unregistering push token:', err.message);
      return res.status(500).json({ error: 'Nie udało się usunąć tokenu powiadomień.' });
    }
  }

  const existing = inMemoryDeviceTokens.get(cleanToken);
  if (existing && (!cleanEmail || existing.userEmail === cleanEmail)) {
    inMemoryDeviceTokens.delete(cleanToken);
  }
  return res.json({ success: true });
});

const ORDER_STATUS_FLOW = ['paid', 'shipped', 'in_transit', 'delivered', 'completed'];

async function createSystemNotification({ targetEmail, title, message, type = 'success', senderEmail = 'targ@czytella.pl' }) {
  const notifId = `notif_ord_${Date.now()}_${Math.random().toString(36).slice(2, 7)}`;
  const cleanTarget = targetEmail ? String(targetEmail).trim().toLowerCase() : null;
  if (pool) {
    await pool.query(
      `INSERT INTO notifications (id, target_email, title, message, type, sender_email, created_at)
       VALUES ($1, $2, $3, $4, $5, $6, NOW())`,
      [notifId, cleanTarget, title, message, type, senderEmail]
    );
  } else {
    inMemoryNotifications.unshift({
      id: notifId,
      targetEmail: cleanTarget,
      title,
      message,
      type,
      senderEmail,
      createdAt: new Date().toISOString(),
    });
  }
  dispatchPushNotification({
    targetEmail: cleanTarget,
    title,
    message,
    type,
    data: { notificationId: notifId },
  });
  return notifId;
}

function mapOrderRow(r) {
  return {
    id: r.id,
    buyerId: r.buyer_id,
    buyerEmail: r.buyer_email,
    buyerName: r.buyer_name,
    buyerPhone: r.buyer_phone || '',
    buyerPostalCity: r.buyer_postal_city || '',
    paymentMethod: r.payment_method || 'blik',
    paymentStatus: r.payment_status || (r.payment_method === 'cod' ? 'cod_pending' : 'paid'),
    settlementStatus: r.settlement_status || 'pending',
    platformFee: Number(r.platform_fee || 0),
    sellerPayout: Number(r.seller_payout != null ? r.seller_payout : (r.items_total || 0)),
    deliveryProvider: r.delivery_provider,
    deliveryProviderName: r.delivery_provider_name,
    deliveryCost: Number(r.delivery_cost || 0),
    deliveryAddress: r.delivery_address || '',
    paczkomatCode: r.paczkomat_code || '',
    items: Array.isArray(r.items_json) ? r.items_json : [],
    itemsTotal: Number(r.items_total || 0),
    totalAmount: Number(r.total_amount || 0),
    status: r.status || 'paid',
    trackingNumber: r.tracking_number || '',
    labelGenerated: Boolean(r.label_generated),
    labelGeneratedAt: r.label_generated_at || null,
    buyerConfirmedAt: r.buyer_confirmed_at || null,
    issueStatus: r.issue_status || null,
    issueReason: r.issue_reason || null,
    issueDescription: r.issue_description || null,
    issueCreatedAt: r.issue_created_at || null,
    returnStatus: r.return_status || null,
    returnType: r.return_type || null,
    returnReason: r.return_reason || null,
    returnDescription: r.return_description || null,
    returnResolutionNote: r.return_resolution_note || null,
    returnCreatedAt: r.return_created_at || null,
    returnUpdatedAt: r.return_updated_at || null,
    stripeSessionId: r.stripe_session_id || null,
    stripePaymentIntentId: r.stripe_payment_intent_id || null,
    stripeTransferId: r.stripe_transfer_id || null,
    stripeRefundId: r.stripe_refund_id || null,
    inpostShipmentId: r.inpost_shipment_id || null,
    sellerOrderCleared: Boolean(r.seller_order_cleared),
    sellerDisputeCleared: Boolean(r.seller_dispute_cleared),
    sellerSettlementCleared: Boolean(r.seller_settlement_cleared),
    createdAt: r.created_at,
    updatedAt: r.updated_at,
  };
}

// GET /api/orders?buyerId=...&email=...&sellerId=...
app.get('/api/orders', requireAuth(), async (req, res) => {
  const buyerId = String(req.query.buyerId || '').trim();
  const buyerEmail = String(req.query.email || '').trim().toLowerCase();
  const sellerId = String(req.query.sellerId || '').trim();
  if (!buyerId && !buyerEmail && !sellerId) {
    return res.status(400).json({ error: 'Missing buyerId, email or sellerId' });
  }

  if (pool) {
    try {
      if (sellerId) {
        const { rows } = await pool.query(
          `SELECT * FROM orders
           WHERE EXISTS (
             SELECT 1 FROM jsonb_array_elements(items_json) AS elem
             WHERE elem->>'sellerId' = $1
           )
           ORDER BY created_at DESC`,
          [sellerId]
        );
        return res.json(rows.map(mapOrderRow));
      }
      const { rows } = await pool.query(
        `SELECT * FROM orders
         WHERE ($1 <> '' AND buyer_id = $1) OR ($2 <> '' AND LOWER(buyer_email) = $2)
         ORDER BY created_at DESC`,
        [buyerId, buyerEmail]
      );
      return res.json(rows.map(mapOrderRow));
    } catch (err) {
      console.error('Error fetching orders:', err.message);
      return res.status(500).json({ error: 'Błąd podczas pobierania zamówień' });
    }
  }

  if (sellerId) {
    const list = inMemoryOrders.filter(o =>
      Array.isArray(o.items) && o.items.some(it => it.sellerId === sellerId)
    );
    return res.json(list);
  }

  const list = inMemoryOrders.filter(o =>
    (buyerId && o.buyerId === buyerId) ||
    (buyerEmail && String(o.buyerEmail || '').toLowerCase() === buyerEmail)
  );
  return res.json(list);
});

// POST /api/orders
app.post('/api/orders', requireAuth(), writeApiRateLimiter, async (req, res) => {
  const {
    buyerId,
    buyerEmail,
    buyerName,
    buyerPhone,
    buyerPostalCity,
    paymentMethod,
    deliveryProvider,
    deliveryAddress,
    paczkomatCode,
    items,
  } = req.body || {};

  const cleanBuyerId = String(buyerId || '').trim();
  const cleanBuyerEmail = String(buyerEmail || '').trim().toLowerCase();
  const cleanBuyerName = String(buyerName || 'Czytelnik').trim();
  const cleanBuyerPhone = String(buyerPhone || '').trim();
  const cleanBuyerPostalCity = String(buyerPostalCity || '').trim();
  const cleanPaymentMethod = String(paymentMethod || 'blik').trim();

  if (!cleanBuyerId || !cleanBuyerEmail) {
    return res.status(400).json({ error: 'Musisz być zalogowany, aby złożyć zamówienie.' });
  }
  if (!Array.isArray(items) || items.length === 0) {
    return res.status(400).json({ error: 'Koszyk jest pusty.' });
  }

  const providerCfg = DELIVERY_PROVIDERS[deliveryProvider];
  if (!providerCfg) {
    return res.status(400).json({ error: 'Wybierz prawidłowego dostawcę.' });
  }

  const cleanAddress = String(deliveryAddress || '').trim();
  const cleanPaczkomat = String(paczkomatCode || '').trim().toUpperCase();
  if (deliveryProvider === 'inpost_paczkomat' && !cleanPaczkomat && !cleanAddress) {
    return res.status(400).json({ error: 'Podaj kod Paczkomatu lub adres odbioru.' });
  }
  if (deliveryProvider !== 'odbior_osobisty' && deliveryProvider !== 'inpost_paczkomat' && !cleanAddress) {
    return res.status(400).json({ error: 'Podaj adres dostawy.' });
  }

  try {
    const verifiedItems = [];
    for (const item of items) {
      const listingId = String(item.listingId || item.id || '').trim();
      if (!listingId) continue;

      if (pool) {
        const { rows } = await pool.query(
          'SELECT id, title, author, cover_url, seller_id, seller_name, city, type, price, is_sold FROM listings WHERE id = $1',
          [listingId]
        );
        if (rows.length === 0) {
          return res.status(404).json({ error: `Ogłoszenie "${item.title || listingId}" nie istnieje lub zostało usunięte.` });
        }
        const row = rows[0];
        if (row.is_sold) {
          return res.status(409).json({ error: `Książka „${row.title}” została już kupiona przez innego użytkownika.` });
        }
        if (row.seller_id === cleanBuyerId) {
          return res.status(400).json({ error: `Nie możesz kupić własnego ogłoszenia („${row.title}”).` });
        }
        if (row.type === 'exchange') {
          return res.status(400).json({ error: `Książka „${row.title}” jest dostępna tylko na wymianę.` });
        }
        const price = Number(row.price || item.price || 0);
        if (price <= 0) {
          return res.status(400).json({ error: `Książka „${row.title}” nie ma określonej ceny.` });
        }
        verifiedItems.push({
          listingId: row.id,
          title: row.title,
          author: row.author,
          coverUrl: row.cover_url || item.coverUrl || null,
          price,
          sellerId: row.seller_id,
          sellerName: row.seller_name,
          sellerCity: row.city,
        });
      } else {
        const found = inMemoryListings.find(l => l.id === listingId);
        if (!found) {
          return res.status(404).json({ error: `Ogłoszenie "${item.title || listingId}" nie istnieje.` });
        }
        if (found.isSold) {
          return res.status(409).json({ error: `Książka „${found.book?.title || ''}” została już kupiona.` });
        }
        if (found.sellerId === cleanBuyerId) {
          return res.status(400).json({ error: 'Nie możesz kupić własnego ogłoszenia.' });
        }
        const price = Number(found.price || item.price || 0);
        verifiedItems.push({
          listingId: found.id,
          title: found.book?.title || item.title || 'Książka',
          author: found.book?.author || item.author || '',
          coverUrl: found.book?.coverUrl || item.coverUrl || null,
          price,
          sellerId: found.sellerId,
          sellerName: found.sellerName,
          sellerCity: found.city,
        });
      }
    }

    if (verifiedItems.length === 0) {
      return res.status(400).json({ error: 'Brak prawidłowych książek w zamówieniu.' });
    }

    const commission = calculateOrderCommission(verifiedItems);
    const itemsWithCommission = commission.items;
    const itemsTotal = commission.itemsTotal;
    const deliveryCost = Number(providerCfg.cost || 0);
    const totalAmount = Number((itemsTotal + deliveryCost).toFixed(2));
    const platformFee = commission.platformFee;
    const sellerPayout = commission.sellerPayout;
    const useStripeCheckout = Boolean(stripe) && cleanPaymentMethod !== 'cod';
    if (cleanPaymentMethod !== 'cod' && !stripe) {
      return res.status(503).json({
        error: 'Płatności online (Stripe) nie są skonfigurowane na serwerze. Wybierz płatność przy odbiorze.',
      });
    }
    const initialStatus = useStripeCheckout ? 'awaiting_payment' : 'paid';
    const paymentStatus = cleanPaymentMethod === 'cod'
      ? 'cod_pending'
      : (useStripeCheckout ? 'pending_payment' : 'paid');
    const settlementStatus = 'pending';
    const orderId = `ord_${Date.now()}_${Math.random().toString(36).slice(2, 6)}`;
    const trackingNumber = `${providerCfg.prefix}-${Date.now().toString().slice(-8)}`;
    const nowIso = new Date().toISOString();

    const orderObj = {
      id: orderId,
      buyerId: cleanBuyerId,
      buyerEmail: cleanBuyerEmail,
      buyerName: cleanBuyerName,
      buyerPhone: cleanBuyerPhone,
      buyerPostalCity: cleanBuyerPostalCity,
      paymentMethod: cleanPaymentMethod,
      paymentStatus,
      settlementStatus,
      platformFee,
      sellerPayout,
      deliveryProvider,
      deliveryProviderName: providerCfg.name,
      deliveryCost,
      deliveryAddress: cleanAddress,
      paczkomatCode: cleanPaczkomat,
      items: itemsWithCommission,
      itemsTotal,
      totalAmount,
      status: initialStatus,
      trackingNumber,
      labelGenerated: false,
      labelGeneratedAt: null,
      buyerConfirmedAt: null,
      issueStatus: null,
      issueReason: null,
      issueDescription: null,
      issueCreatedAt: null,
      returnStatus: null,
      returnType: null,
      returnReason: null,
      returnDescription: null,
      returnResolutionNote: null,
      returnCreatedAt: null,
      returnUpdatedAt: null,
      stripeSessionId: null,
      stripePaymentIntentId: null,
      stripeTransferId: null,
      stripeRefundId: null,
      createdAt: nowIso,
      updatedAt: nowIso,
    };

    let checkoutUrl = null;
    let clientSecret = null;
    let embeddedMode = false;
    if (useStripeCheckout) {
      const lineItems = verifiedItems.map(it => ({
        price_data: {
          currency: 'pln',
          product_data: {
            name: it.title,
            description: it.author ? `Autor: ${it.author}` : undefined,
          },
          unit_amount: Math.round(Number(it.price) * 100),
        },
        quantity: 1,
      }));
      if (deliveryCost > 0) {
        lineItems.push({
          price_data: {
            currency: 'pln',
            product_data: { name: `Dostawa: ${providerCfg.name}` },
            unit_amount: Math.round(deliveryCost * 100),
          },
          quantity: 1,
        });
      }
      const isAndroid = String(req.body?.platform || '').toLowerCase() === 'android';
      const wantsEmbedded = req.body?.embedded === true && Boolean(stripePublishableKey);
      const returnUrls = buildStripeReturnUrls(req, isAndroid, {
        success: { payment: 'success', orderId },
        cancel: { payment: 'cancelled', orderId },
      });
      const session = await createStripeCheckoutSession({
        lineItems,
        customerEmail: cleanBuyerEmail,
        orderId,
        platformFee,
        sellerPayout,
        returnUrls,
        paymentMethod: cleanPaymentMethod,
        embedded: wantsEmbedded,
      });
      checkoutUrl = session.url || null;
      clientSecret = session.client_secret || null;
      embeddedMode = Boolean(wantsEmbedded && clientSecret);
      orderObj.stripeSessionId = session.id;
    }

    if (pool) {
      await pool.query(
        `INSERT INTO orders (
          id, buyer_id, buyer_email, buyer_name, buyer_phone, buyer_postal_city,
          payment_method, payment_status, settlement_status, platform_fee, seller_payout,
          delivery_provider, delivery_provider_name, delivery_cost, delivery_address, paczkomat_code,
          items_json, items_total, total_amount, status, tracking_number, label_generated, stripe_session_id
        ) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, $13, $14, $15, $16, $17, $18, $19, $20, $21, false, $22)`,
        [
          orderId,
          cleanBuyerId,
          cleanBuyerEmail,
          cleanBuyerName,
          cleanBuyerPhone,
          cleanBuyerPostalCity,
          cleanPaymentMethod,
          paymentStatus,
          settlementStatus,
          platformFee,
          sellerPayout,
          deliveryProvider,
          providerCfg.name,
          deliveryCost,
          cleanAddress,
          cleanPaczkomat,
          JSON.stringify(itemsWithCommission),
          orderObj.itemsTotal,
          totalAmount,
          initialStatus,
          trackingNumber,
          orderObj.stripeSessionId,
        ]
      );

      if (!useStripeCheckout) {
        for (const it of verifiedItems) {
          await pool.query('UPDATE listings SET is_sold = true WHERE id = $1', [it.listingId]);
        }
      }
    } else {
      inMemoryOrders.unshift(orderObj);
      if (!useStripeCheckout) {
        for (const it of verifiedItems) {
          const idx = inMemoryListings.findIndex(l => l.id === it.listingId);
          if (idx !== -1) inMemoryListings[idx].isSold = true;
        }
      }
    }

    const titlesSummary = verifiedItems.map(i => `„${i.title}”`).join(', ');
    const destinationText = cleanPaczkomat
      ? `Paczkomat ${cleanPaczkomat}${cleanAddress ? ` (${cleanAddress})` : ''}`
      : (cleanAddress || 'Odbiór osobisty');

    if (useStripeCheckout) {
      await createSystemNotification({
        targetEmail: cleanBuyerEmail,
        title: `⏳ Zamówienie utworzone – oczekuje na płatność`,
        message: `Zamówienie ${orderId} (${titlesSummary}, ${totalAmount.toFixed(2)} zł) oczekuje na opłacenie przez Stripe. Po zaksięgowaniu płatności sprzedawca otrzyma instrukcję wysyłki.`,
        type: 'info',
      });
    } else {
      await createSystemNotification({
        targetEmail: cleanBuyerEmail,
        title: `📦 Zamówienie przyjęte – ${providerCfg.name}`,
        message: `Kupiono: ${titlesSummary} (${totalAmount.toFixed(2)} zł). Dostawca: ${providerCfg.name} (${destinationText}). Numer przesyłki: ${trackingNumber}. Powiadomimy Cię o kolejnych etapach dostawy!`,
        type: 'success',
      });

      // Notify each seller only once order is paid or COD
      for (const it of verifiedItems) {
        let sellerEmail = null;
        if (pool) {
          const uRes = await pool.query('SELECT email FROM users WHERE id = $1 LIMIT 1', [it.sellerId]);
          if (uRes.rows.length > 0) sellerEmail = uRes.rows[0].email;
        } else {
          const u = Object.values(inMemoryUsers).find(u => u.id === it.sellerId);
          if (u) sellerEmail = u.email;
        }
        if (sellerEmail) {
          await createSystemNotification({
            targetEmail: sellerEmail,
            title: '💰 Nowe zamówienie! Instrukcja wysyłki',
            message: `Użytkownik ${cleanBuyerName} kupił Twoją książkę „${it.title}” za ${Number(it.price).toFixed(2)} zł. Instrukcja wysyłki: Otwórz Panel Sprzedawcy, wygeneruj etykietę dla przesyłki ${trackingNumber} (${providerCfg.name} -> ${destinationText}) i nadaj paczkę.`,
            type: 'success',
          });
        }
      }
    }

    return res.status(201).json({
      success: true,
      order: orderObj,
      checkoutUrl,
      clientSecret,
      publishableKey: embeddedMode ? stripePublishableKey : null,
      embedded: embeddedMode,
      stripeEnabled: useStripeCheckout,
    });
  } catch (err) {
    console.error('Error creating order:', err.message);
    return res.status(500).json({ error: `Nie udało się złożyć zamówienia: ${err.message}` });
  }
});

async function findOrderById(orderId) {
  if (pool) {
    const { rows } = await pool.query('SELECT * FROM orders WHERE id = $1', [orderId]);
    if (rows.length === 0) return null;
    return mapOrderRow(rows[0]);
  }
  return inMemoryOrders.find(o => o.id === orderId) || null;
}

function isOrderAwaitingPayment(order) {
  return Boolean(order && (order.status === 'awaiting_payment' || order.paymentStatus === 'pending_payment'));
}

async function resolveSellerEmailsForOrder(order) {
  const emails = new Set();
  for (const it of (order.items || [])) {
    if (!it.sellerId) continue;
    if (pool) {
      const uRes = await pool.query('SELECT email FROM users WHERE id = $1 LIMIT 1', [it.sellerId]);
      if (uRes.rows.length > 0 && uRes.rows[0].email) emails.add(uRes.rows[0].email);
    } else {
      const u = Object.values(inMemoryUsers).find(u => u.id === it.sellerId);
      if (u && u.email) emails.add(u.email);
    }
  }
  return Array.from(emails);
}

function buildStripeReturnUrls(req, isAndroid, { success, cancel }) {
  const successQs = new URLSearchParams(success).toString();
  const cancelQs = new URLSearchParams(cancel).toString();
  if (isAndroid) {
    const protoHeader = String(req.headers['x-forwarded-proto'] || req.protocol || 'https').split(',')[0].trim();
    const host = String(req.headers['x-forwarded-host'] || req.get('host') || 'czytella-production.up.railway.app').split(',')[0].trim();
    const proto = host.includes('localhost') || host.startsWith('127.0.0.1') ? protoHeader : 'https';
    const serverBase = String(process.env.BACKEND_PUBLIC_URL || `${proto}://${host}`).replace(/\/$/, '');
    return {
      successUrl: `${serverBase}/api/payments/return?${successQs}`,
      cancelUrl: `${serverBase}/api/payments/return?${cancelQs}`,
    };
  }
  return {
    successUrl: `${appBaseUrl}/?${successQs}`,
    cancelUrl: `${appBaseUrl}/?${cancelQs}`,
  };
}

// GET /api/payments/return — HTTPS bridge from Stripe back to the Android APK deep link
app.get('/api/payments/return', (req, res) => {
  const allowed = {};
  for (const key of ['payment', 'orderId', 'connect']) {
    if (req.query[key] !== undefined && String(req.query[key]).trim() !== '') {
      allowed[key] = String(req.query[key]).trim();
    }
  }
  const qs = new URLSearchParams(allowed).toString();
  const deepLink = `czytella://payment-return${qs ? `?${qs}` : ''}`;
  const webFallback = `${appBaseUrl}/${qs ? `?${qs}` : ''}`;
  const safeDeepLink = JSON.stringify(deepLink);
  const safeDeepLinkAttr = deepLink.replace(/"/g, '&quot;');
  const safeWebAttr = webFallback.replace(/"/g, '&quot;');
  res.setHeader('Content-Type', 'text/html; charset=utf-8');
  return res.send(`<!DOCTYPE html>
<html lang="pl">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <title>Powrót do Czytelli</title>
  <style>
    body { font-family: system-ui, sans-serif; background: #121612; color: #e8ece8; display: flex; align-items: center; justify-content: center; min-height: 100vh; margin: 0; padding: 20px; text-align: center; }
    .card { max-width: 380px; background: #1b231c; border: 1px solid #2e3d30; border-radius: 16px; padding: 24px; }
    .btn { display: inline-block; margin-top: 16px; padding: 12px 20px; border-radius: 10px; background: #1e5128; color: #fff; text-decoration: none; font-weight: 700; }
    .sub { display: inline-block; margin-top: 12px; font-size: 13px; color: #b8c2b8; }
  </style>
</head>
<body>
  <div class="card">
    <h2>Powrót do aplikacji Czytella</h2>
    <p>Za chwilę nastąpi powrót do aplikacji...</p>
    <a class="btn" href="${safeDeepLinkAttr}">Otwórz Czytella</a><br/>
    <a class="sub" href="${safeWebAttr}">Otwórz w przeglądarce</a>
  </div>
  <script>
    window.location.href = ${safeDeepLink};
  </script>
</body>
</html>`);
});

async function createStripeCheckoutSession({
  lineItems,
  customerEmail,
  orderId,
  platformFee = 0,
  sellerPayout = 0,
  returnUrls,
  paymentMethod = 'blik',
  embedded = false,
}) {
  const stripeMetadata = {
    orderId,
    platformFee: String(Number(platformFee || 0).toFixed(2)),
    sellerPayout: String(Number(sellerPayout || 0).toFixed(2)),
    commissionRecipient: COMMISSION_RECIPIENT_URL,
  };
  const baseParams = {
    mode: 'payment',
    customer_email: customerEmail || undefined,
    line_items: lineItems,
    payment_intent_data: {
      transfer_group: orderId,
      metadata: stripeMetadata,
    },
    metadata: stripeMetadata,
  };
  if (embedded) {
    baseParams.ui_mode = 'embedded_page';
    baseParams.return_url = returnUrls.successUrl;
  } else {
    baseParams.success_url = returnUrls.successUrl;
    baseParams.cancel_url = returnUrls.cancelUrl;
  }

  const supportedMethods = ['blik', 'card', 'revolut_pay', 'klarna'];
  const preferred = String(paymentMethod || '').toLowerCase();
  const orderedMethods = supportedMethods.includes(preferred)
    ? [preferred, ...supportedMethods.filter(m => m !== preferred)]
    : supportedMethods;

  try {
    return await stripe.checkout.sessions.create({
      ...baseParams,
      payment_method_types: orderedMethods,
    });
  } catch (err) {
    const msg = String(err?.message || '').toLowerCase();
    if (err?.param === 'payment_method_types' || msg.includes('payment method') || msg.includes('payment_method_types')) {
      return await stripe.checkout.sessions.create(baseParams);
    }
    throw err;
  }
}

// GET /api/payments/embedded-checkout — Embedded Stripe Checkout page for Android WebView
app.get('/api/payments/embedded-checkout', (req, res) => {
  const clientSecret = String(req.query.clientSecret || '').trim();
  const orderId = String(req.query.orderId || '').trim();
  if (!stripePublishableKey || !clientSecret) {
    return res.status(400).send('<html><body><p>Brak danych płatności Stripe Embedded Checkout.</p></body></html>');
  }
  const safePk = JSON.stringify(stripePublishableKey);
  const safeSecret = JSON.stringify(clientSecret);
  const safeOrderId = JSON.stringify(orderId);
  res.setHeader('Content-Type', 'text/html; charset=utf-8');
  return res.send(`<!DOCTYPE html>
<html lang="pl">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=no" />
  <title>Płatność Czytella</title>
  <script src="https://js.stripe.com/v3/"></script>
  <style>
    html, body { margin: 0; padding: 8px; background: #fff; font-family: system-ui, sans-serif; }
    #checkout { width: 100%; min-height: 420px; }
  </style>
</head>
<body>
  <div id="checkout"></div>
  <script>
    (async function () {
      try {
        var stripe = Stripe(${safePk});
        var checkout = await stripe.initEmbeddedCheckout({
          fetchClientSecret: function () { return Promise.resolve(${safeSecret}); },
          onComplete: function () {
            var payload = JSON.stringify({ type: 'complete', orderId: ${safeOrderId} });
            if (window.CzytellaStripeChannel && window.CzytellaStripeChannel.postMessage) {
              window.CzytellaStripeChannel.postMessage(payload);
            }
          }
        });
        checkout.mount('#checkout');
      } catch (e) {
        document.getElementById('checkout').innerHTML =
          '<p style="color:#b91c1c;padding:16px;">Nie udało się uruchomić płatności Stripe: ' + (e && e.message ? e.message : e) + '</p>';
      }
    })();
  </script>
</body>
</html>`);
});

// POST /api/orders/:id/verify-stripe — checks Stripe session status immediately after Embedded Checkout completes
app.post('/api/orders/:id/verify-stripe', requireAuth(), async (req, res) => {
  if (!stripe) {
    return res.status(503).json({ error: 'Stripe nie jest skonfigurowany na serwerze.' });
  }
  const orderId = String(req.params.id || '').trim();
  try {
    const order = await findOrderById(orderId);
    if (!order) {
      return res.status(404).json({ error: 'Zamówienie nie istnieje.' });
    }
    if (!order.stripeSessionId) {
      return res.json({ success: true, paid: order.paymentStatus === 'paid', order });
    }
    const session = await stripe.checkout.sessions.retrieve(order.stripeSessionId);
    const isPaid = session && session.payment_status === 'paid';
    if (isPaid && isOrderAwaitingPayment(order)) {
      const paymentIntentId = typeof session.payment_intent === 'string'
        ? session.payment_intent
        : session.payment_intent?.id || null;
      if (pool) {
        await pool.query(
          `UPDATE orders SET
             status = CASE WHEN status = 'awaiting_payment' THEN 'paid' ELSE status END,
             payment_status = 'paid',
             stripe_payment_intent_id = COALESCE($1, stripe_payment_intent_id),
             updated_at = NOW()
           WHERE id = $2`,
          [paymentIntentId, orderId]
        );
        for (const it of (order.items || [])) {
          if (it.listingId) {
            await pool.query('UPDATE listings SET is_sold = true WHERE id = $1', [it.listingId]);
          }
        }
      } else {
        if (order.status === 'awaiting_payment') order.status = 'paid';
        order.paymentStatus = 'paid';
        if (paymentIntentId) order.stripePaymentIntentId = paymentIntentId;
        order.updatedAt = new Date().toISOString();
        for (const it of (order.items || [])) {
          const idx = inMemoryListings.findIndex(l => l.id === it.listingId);
          if (idx !== -1) inMemoryListings[idx].isSold = true;
        }
      }
    }
    const updatedOrder = await findOrderById(orderId);
    return res.json({
      success: true,
      paid: Boolean(isPaid || (updatedOrder && updatedOrder.paymentStatus === 'paid')),
      order: updatedOrder,
    });
  } catch (err) {
    console.error('Error verifying Stripe session:', err.message);
    return res.status(500).json({ error: 'Nie udało się zweryfikować płatności Stripe.' });
  }
});

// POST /api/orders/:id/resume-payment
app.post('/api/orders/:id/resume-payment', requireAuth(), writeApiRateLimiter, async (req, res) => {
  if (!stripe) {
    return res.status(503).json({
      error: 'Płatności online (Stripe) nie są skonfigurowane na serwerze.',
    });
  }
  const orderId = String(req.params.id || '').trim();
  try {
    const order = await findOrderById(orderId);
    if (!order) {
      return res.status(404).json({ error: 'Zamówienie nie istnieje.' });
    }
    if (!isOrderAwaitingPayment(order)) {
      return res.status(400).json({ error: 'To zamówienie zostało już opłacone lub rozliczone.' });
    }

    const isAndroid = String(req.body?.platform || '').toLowerCase() === 'android';
    const wantsEmbedded = req.body?.embedded === true && Boolean(stripePublishableKey);
    const returnUrls = buildStripeReturnUrls(req, isAndroid, {
      success: { payment: 'success', orderId },
      cancel: { payment: 'cancelled', orderId },
    });

    const lineItems = (order.items || []).map(it => ({
      price_data: {
        currency: 'pln',
        product_data: {
          name: it.title || 'Książka',
          description: it.author ? `Autor: ${it.author}` : undefined,
        },
        unit_amount: Math.round(Number(it.price || 0) * 100),
      },
      quantity: 1,
    }));
    if (Number(order.deliveryCost || 0) > 0) {
      lineItems.push({
        price_data: {
          currency: 'pln',
          product_data: { name: `Dostawa: ${order.deliveryProviderName}` },
          unit_amount: Math.round(Number(order.deliveryCost) * 100),
        },
        quantity: 1,
      });
    }

    const session = await createStripeCheckoutSession({
      lineItems,
      customerEmail: order.buyerEmail || undefined,
      orderId,
      platformFee: order.platformFee || 0,
      sellerPayout: order.sellerPayout != null ? order.sellerPayout : (order.itemsTotal || 0),
      returnUrls,
      paymentMethod: order.paymentMethod || 'blik',
      embedded: wantsEmbedded,
    });

    if (pool) {
      await pool.query(
        'UPDATE orders SET stripe_session_id = $1, updated_at = NOW() WHERE id = $2',
        [session.id, orderId]
      );
    } else {
      order.stripeSessionId = session.id;
      order.updatedAt = new Date().toISOString();
    }

    const updatedOrder = await findOrderById(orderId);
    const embeddedMode = Boolean(wantsEmbedded && session.client_secret);
    return res.json({
      success: true,
      checkoutUrl: session.url || null,
      clientSecret: session.client_secret || null,
      publishableKey: embeddedMode ? stripePublishableKey : null,
      embedded: embeddedMode,
      order: updatedOrder,
    });
  } catch (err) {
    console.error('Error resuming payment:', err.message);
    return res.status(500).json({ error: 'Nie udało się wznowić płatności Stripe.' });
  }
});

// POST /api/orders/:id/advance-delivery
app.post('/api/orders/:id/advance-delivery', requireAuth(), writeApiRateLimiter, async (req, res) => {
  const orderId = String(req.params.id || '').trim();
  try {
    const order = await findOrderById(orderId);
    if (!order) {
      return res.status(404).json({ error: 'Zamówienie nie istnieje.' });
    }

    if (isOrderAwaitingPayment(order)) {
      return res.status(400).json({ error: 'Zamówienie nie zostało jeszcze opłacone.' });
    }

    const currentIdx = ORDER_STATUS_FLOW.indexOf(order.status);
    if (currentIdx === -1) {
      return res.status(400).json({ error: 'Nieprawidłowy status zamówienia do aktualizacji dostawy.' });
    }
    const nextIdx = currentIdx < ORDER_STATUS_FLOW.length - 1 ? currentIdx + 1 : currentIdx;
    const nextStatus = ORDER_STATUS_FLOW[nextIdx];

    if (nextStatus === order.status) {
      return res.json({ success: true, order, changed: false });
    }

    const nowIso = new Date().toISOString();
    const markLabel = nextStatus === 'shipped' && !order.labelGenerated;
    const markCompleted = nextStatus === 'completed';

    if (pool) {
      await pool.query(
        `UPDATE orders SET
           status = $1,
           label_generated = CASE WHEN $2 THEN true ELSE label_generated END,
           label_generated_at = CASE WHEN $2 AND label_generated_at IS NULL THEN NOW() ELSE label_generated_at END,
           buyer_confirmed_at = CASE WHEN $3 THEN NOW() ELSE buyer_confirmed_at END,
           payment_status = CASE WHEN $3 AND payment_status = 'cod_pending' THEN 'paid' ELSE payment_status END,
           settlement_status = CASE WHEN $3 AND settlement_status = 'pending' THEN 'settled' ELSE settlement_status END,
           updated_at = NOW()
         WHERE id = $4`,
        [nextStatus, markLabel, markCompleted, orderId]
      );
    } else {
      order.status = nextStatus;
      if (markLabel) {
        order.labelGenerated = true;
        order.labelGeneratedAt = order.labelGeneratedAt || nowIso;
      }
      if (markCompleted) {
        order.buyerConfirmedAt = nowIso;
        if (order.paymentStatus === 'cod_pending') order.paymentStatus = 'paid';
        if (order.settlementStatus === 'pending') order.settlementStatus = 'settled';
      }
      order.updatedAt = nowIso;
    }

    const updatedOrder = await findOrderById(orderId);
    const titlesSummary = (order.items || []).map(i => `„${i.title}”`).join(', ');
    let notifTitle = '🚚 Aktualizacja dostawy';
    let notifMsg = '';
    if (nextStatus === 'shipped') {
      notifTitle = `📦 Przesyłka nadana (${order.deliveryProviderName})`;
      notifMsg = `Twoje zamówienie (${titlesSummary}) zostało nadane przez sprzedawcę. Numer przesyłki: ${order.trackingNumber}.`;
    } else if (nextStatus === 'in_transit') {
      notifTitle = `🚚 Przesyłka w drodze (${order.deliveryProviderName})`;
      notifMsg = `Paczka z książkami (${titlesSummary}) o numerze ${order.trackingNumber} jest już w drodze do Ciebie!`;
    } else if (nextStatus === 'delivered') {
      notifTitle = `📬 Przesyłka dostarczona! (${order.deliveryProviderName})`;
      const targetPlace = order.paczkomatCode
        ? `Paczkomatu ${order.paczkomatCode}`
        : (order.deliveryAddress || 'wskazanego miejsca');
      notifMsg = `Twoja paczka (${titlesSummary}, nr ${order.trackingNumber}) dotarła do ${targetPlace}. Potwierdź odbiór w Panelu Kupującego!`;
    } else if (nextStatus === 'completed') {
      notifTitle = '✅ Zamówienie zakończone';
      notifMsg = `Potwierdzono odbiór zamówienia (${titlesSummary}). Dziękujemy za zakupy na Czytelli!`;
    }

    await createSystemNotification({
      targetEmail: order.buyerEmail,
      title: notifTitle,
      message: notifMsg,
      type: 'success',
    });

    return res.json({ success: true, order: updatedOrder, changed: true });
  } catch (err) {
    console.error('Error advancing delivery:', err.message);
    return res.status(500).json({ error: 'Nie udało się zaktualizować statusu dostawy.' });
  }
});

// POST /api/orders/:id/generate-label
app.post('/api/orders/:id/generate-label', requireAuth(), writeApiRateLimiter, async (req, res) => {
  const orderId = String(req.params.id || '').trim();
  try {
    const order = await findOrderById(orderId);
    if (!order) {
      return res.status(404).json({ error: 'Zamówienie nie istnieje.' });
    }
    if (isOrderAwaitingPayment(order)) {
      return res.status(400).json({ error: 'Nie można wygenerować etykiety dla nieopłaconego zamówienia.' });
    }

    let inpostShipmentId = order.inpostShipmentId || null;
    let trackingNumber = order.trackingNumber;

    if (isInpostProvider(order.deliveryProvider) && isInpostConfigured() && !inpostShipmentId) {
      try {
        const shipment = await createShipmentForOrder(order);
        if (shipment.shipmentId) {
          inpostShipmentId = shipment.shipmentId;
        }
        if (shipment.trackingNumber) {
          trackingNumber = shipment.trackingNumber;
        }
      } catch (shipErr) {
        console.error('InPost ShipX create shipment error:', shipErr.message);
        return res.status(shipErr.status && shipErr.status < 500 ? 400 : 502).json({
          error: `InPost ShipX: ${shipErr.message}`,
        });
      }
    }

    const nowIso = new Date().toISOString();
    if (pool) {
      await pool.query(
        `UPDATE orders SET
           label_generated = true,
           label_generated_at = COALESCE(label_generated_at, NOW()),
           inpost_shipment_id = COALESCE($1, inpost_shipment_id),
           tracking_number = COALESCE(NULLIF($2, ''), tracking_number),
           updated_at = NOW()
         WHERE id = $3`,
        [inpostShipmentId, trackingNumber, orderId]
      );
    } else {
      order.labelGenerated = true;
      order.labelGeneratedAt = order.labelGeneratedAt || nowIso;
      if (inpostShipmentId) order.inpostShipmentId = inpostShipmentId;
      if (trackingNumber) order.trackingNumber = trackingNumber;
      order.updatedAt = nowIso;
    }
    const updatedOrder = await findOrderById(orderId);
    return res.json({
      success: true,
      order: updatedOrder,
      inpostConfigured: isInpostConfigured(),
      hasPdfLabel: Boolean(updatedOrder && updatedOrder.inpostShipmentId && isInpostConfigured()),
    });
  } catch (err) {
    console.error('Error generating label:', err.message);
    return res.status(500).json({ error: 'Nie udało się wygenerować etykiety.' });
  }
});

// GET /api/orders/:id/label?format=A6|A4 (downloads official PDF label from InPost ShipX)
app.get('/api/orders/:id/label', requireAuth({ allowQueryToken: true }), async (req, res) => {
  const orderId = String(req.params.id || '').trim();
  try {
    const order = await findOrderById(orderId);
    if (!order) {
      return res.status(404).json({ error: 'Zamówienie nie istnieje.' });
    }
    if (!isInpostConfigured()) {
      return res.status(503).json({ error: 'InPost ShipX nie jest skonfigurowany na serwerze.' });
    }
    if (!order.inpostShipmentId) {
      return res.status(400).json({ error: 'Najpierw wygeneruj etykietę InPost dla tego zamówienia.' });
    }
    const format = String(req.query.format || 'A6').toUpperCase() === 'A4' ? 'A4' : 'A6';
    const { buffer, contentType } = await fetchShipmentLabelPdf(order.inpostShipmentId, format);
    const safeTracking = String(order.trackingNumber || order.id).replace(/[^a-zA-Z0-9_-]/g, '');
    res.setHeader('Content-Type', contentType);
    res.setHeader('Content-Disposition', `inline; filename="etykieta-inpost-${safeTracking}.pdf"`);
    return res.send(buffer);
  } catch (err) {
    console.error('InPost label PDF error:', err.message);
    return res.status(502).json({ error: `Nie udało się pobrać etykiety PDF z InPost: ${err.message}` });
  }
});

// GET /api/orders/:id/inpost-status (syncs tracking number & delivery status from InPost ShipX)
app.get('/api/orders/:id/inpost-status', requireAuth(), async (req, res) => {
  const orderId = String(req.params.id || '').trim();
  try {
    const order = await findOrderById(orderId);
    if (!order) {
      return res.status(404).json({ error: 'Zamówienie nie istnieje.' });
    }
    if (!isInpostConfigured() || !order.inpostShipmentId) {
      return res.json({ success: true, synced: false, order });
    }

    const statusInfo = await fetchShipmentStatus(order.inpostShipmentId);
    let nextStatus = order.status;
    if (statusInfo.mappedOrderStatus) {
      const curIdx = ORDER_STATUS_FLOW.indexOf(order.status);
      const mappedIdx = ORDER_STATUS_FLOW.indexOf(statusInfo.mappedOrderStatus);
      if (mappedIdx > curIdx) {
        nextStatus = statusInfo.mappedOrderStatus;
      }
    }

    const nextTracking = statusInfo.trackingNumber || order.trackingNumber;
    if (nextStatus !== order.status || nextTracking !== order.trackingNumber) {
      if (pool) {
        await pool.query(
          `UPDATE orders SET status = $1, tracking_number = $2, updated_at = NOW() WHERE id = $3`,
          [nextStatus, nextTracking, orderId]
        );
      } else {
        order.status = nextStatus;
        order.trackingNumber = nextTracking;
        order.updatedAt = new Date().toISOString();
      }
    }

    const updatedOrder = await findOrderById(orderId);
    return res.json({
      success: true,
      synced: true,
      inpostStatus: statusInfo.inpostStatus,
      order: updatedOrder,
    });
  } catch (err) {
    console.error('InPost status sync error:', err.message);
    return res.status(502).json({ error: `InPost ShipX: ${err.message}` });
  }
});

// GET /api/inpost/config
app.get('/api/inpost/config', (req, res) => {
  return res.json({
    configured: isInpostConfigured(),
    geowidgetToken: getGeowidgetToken(),
  });
});

// GET /api/inpost/geowidget (standalone GeoWidget v5 page for mobile WebView)
app.get('/api/inpost/geowidget', (req, res) => {
  const token = getGeowidgetToken();
  if (!token) {
    return res
      .status(503)
      .send('<html><body><p>Brak skonfigurowanego tokenu InPost GeoWidget.</p></body></html>');
  }
  const safeToken = token.replace(/["'<>\\]/g, '');
  res.setHeader('Content-Type', 'text/html; charset=utf-8');
  return res.send(`<!DOCTYPE html>
<html lang="pl">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=no" />
  <title>Wybierz Paczkomat InPost</title>
  <link rel="stylesheet" href="https://geowidget.inpost.pl/inpost-geowidget.css" />
  <script src="https://geowidget.inpost.pl/inpost-geowidget.js" defer></script>
  <style>
    html, body { margin: 0; padding: 0; width: 100%; height: 100%; overflow: hidden; font-family: sans-serif; }
    inpost-geowidget { display: block; width: 100%; height: 100%; }
  </style>
</head>
<body>
  <inpost-geowidget
    token="${safeToken}"
    language="pl"
    config="parcelCollect"
    onpoint="onPointSelected">
  </inpost-geowidget>
  <script>
    function onPointSelected(point) {
      if (!point) return;
      var payload = {
        name: point.name || '',
        addressLine: (point.address && (point.address.line1 || point.address.line2))
          ? [point.address.line1, point.address.line2].filter(Boolean).join(', ')
          : '',
        locationDescription: point.location_description || ''
      };
      if (window.CzytellaInpostChannel && window.CzytellaInpostChannel.postMessage) {
        window.CzytellaInpostChannel.postMessage(JSON.stringify(payload));
      } else if (window.parent && window.parent !== window) {
        window.parent.postMessage({ type: 'czytella-inpost-point', point: payload }, '*');
      }
    }
  </script>
</body>
</html>`);
});

// GET /api/inpost/points?query=...
app.get('/api/inpost/points', async (req, res) => {
  if (!isInpostConfigured()) {
    return res.status(503).json({ error: 'InPost ShipX nie jest skonfigurowany.' });
  }
  try {
    const query = String(req.query.query || '').trim();
    const page = Number(req.query.page || 1);
    const perPage = Number(req.query.perPage || 12);
    const points = await searchPoints({ query, page, perPage });
    return res.json({ points });
  } catch (err) {
    console.error('InPost points search error:', err.message);
    return res.status(502).json({ error: `Nie udało się wyszukać Paczkomatów: ${err.message}` });
  }
});

// POST /api/orders/:id/confirm-receipt
app.post('/api/orders/:id/confirm-receipt', requireAuth(), writeApiRateLimiter, async (req, res) => {
  const orderId = String(req.params.id || '').trim();
  try {
    const order = await findOrderById(orderId);
    if (!order) {
      return res.status(404).json({ error: 'Zamówienie nie istnieje.' });
    }
    if (isOrderAwaitingPayment(order)) {
      return res.status(400).json({ error: 'Nie można potwierdzić odbioru nieopłaconego zamówienia.' });
    }
    const nowIso = new Date().toISOString();
    const canSettle = order.issueStatus !== 'open' && order.returnStatus !== 'requested' && order.returnStatus !== 'approved';
    const nextSettlement = canSettle ? 'settled' : order.settlementStatus;

    let stripeTransferId = order.stripeTransferId || null;
    if (stripe && canSettle && !stripeTransferId && order.paymentStatus === 'paid') {
      const firstSellerId = (order.items && order.items[0] && order.items[0].sellerId) || null;
      if (firstSellerId && pool) {
        const sRes = await pool.query(
          'SELECT stripe_account_id, stripe_onboarding_completed FROM users WHERE id = $1 LIMIT 1',
          [firstSellerId]
        );
        const sellerRow = sRes.rows[0];
        if (sellerRow && sellerRow.stripe_account_id && sellerRow.stripe_onboarding_completed) {
          const payoutCents = Math.round(
            Number(order.sellerPayout != null ? order.sellerPayout : (order.itemsTotal || 0)) * 100
          );
          if (payoutCents > 0) {
            const transfer = await stripe.transfers.create({
              amount: payoutCents,
              currency: 'pln',
              destination: sellerRow.stripe_account_id,
              transfer_group: order.id,
              metadata: {
                orderId: order.id,
                sellerId: firstSellerId,
                platformFee: String(Number(order.platformFee || 0).toFixed(2)),
                commissionRecipient: COMMISSION_RECIPIENT_URL,
              },
            });
            stripeTransferId = transfer.id;
          }
        }
      }
    }

    if (pool) {
      await pool.query(
        `UPDATE orders SET
           status = 'completed',
           buyer_confirmed_at = COALESCE(buyer_confirmed_at, NOW()),
           payment_status = CASE WHEN payment_status = 'cod_pending' THEN 'paid' ELSE payment_status END,
           settlement_status = $1,
           stripe_transfer_id = COALESCE($2, stripe_transfer_id),
           updated_at = NOW()
         WHERE id = $3`,
        [nextSettlement, stripeTransferId, orderId]
      );
    } else {
      order.status = 'completed';
      order.buyerConfirmedAt = order.buyerConfirmedAt || nowIso;
      if (order.paymentStatus === 'cod_pending') order.paymentStatus = 'paid';
      order.settlementStatus = nextSettlement;
      if (stripeTransferId) order.stripeTransferId = stripeTransferId;
      order.updatedAt = nowIso;
    }

    const updatedOrder = await findOrderById(orderId);
    const titlesSummary = (order.items || []).map(i => `„${i.title}”`).join(', ');
    const sellerEmails = await resolveSellerEmailsForOrder(order);
    const feeInfo = Number(updatedOrder.platformFee || 0) > 0
      ? ` (po potrąceniu 5% prowizji ${COMMISSION_RECIPIENT_URL}: ${Number(updatedOrder.platformFee).toFixed(2)} zł)`
      : '';
    for (const sEmail of sellerEmails) {
      await createSystemNotification({
        targetEmail: sEmail,
        title: '💸 Rozliczenie transakcji – odbiór potwierdzony!',
        message: `Kupujący ${order.buyerName} potwierdził odbiór (${titlesSummary}). Środki w kwocie ${Number(updatedOrder.sellerPayout).toFixed(2)} zł zostały rozliczone do wypłaty${feeInfo}.`,
        type: 'success',
      });
    }

    return res.json({ success: true, order: updatedOrder });
  } catch (err) {
    console.error('Error confirming receipt:', err.message);
    return res.status(500).json({ error: 'Nie udało się potwierdzić odbioru.' });
  }
});

// POST /api/orders/:id/report-issue
app.post('/api/orders/:id/report-issue', requireAuth(), writeApiRateLimiter, async (req, res) => {
  const orderId = String(req.params.id || '').trim();
  const reason = String(req.body?.reason || '').trim();
  const description = String(req.body?.description || '').trim();
  if (!reason) {
    return res.status(400).json({ error: 'Wybierz powód zgłoszenia problemu.' });
  }
  try {
    const order = await findOrderById(orderId);
    if (!order) {
      return res.status(404).json({ error: 'Zamówienie nie istnieje.' });
    }
    const nowIso = new Date().toISOString();
    if (pool) {
      await pool.query(
        `UPDATE orders SET
           issue_status = 'open',
           issue_reason = $1,
           issue_description = $2,
           issue_created_at = NOW(),
           settlement_status = CASE WHEN settlement_status = 'refunded' THEN 'refunded' ELSE 'on_hold' END,
           updated_at = NOW()
         WHERE id = $3`,
        [reason, description, orderId]
      );
    } else {
      order.issueStatus = 'open';
      order.issueReason = reason;
      order.issueDescription = description;
      order.issueCreatedAt = nowIso;
      if (order.settlementStatus !== 'refunded') order.settlementStatus = 'on_hold';
      order.updatedAt = nowIso;
    }

    const updatedOrder = await findOrderById(orderId);
    const sellerEmails = await resolveSellerEmailsForOrder(order);
    for (const sEmail of sellerEmails) {
      await createSystemNotification({
        targetEmail: sEmail,
        title: `⚠️ Zgłoszono problem do zamówienia ${orderId}`,
        message: `Kupujący ${order.buyerName} zgłosił problem: „${reason}”${description ? ` (${description})` : ''}. Odpowiedz w Panelu Sprzedawcy.`,
        type: 'warning',
      });
    }
    return res.json({ success: true, order: updatedOrder });
  } catch (err) {
    console.error('Error reporting issue:', err.message);
    return res.status(500).json({ error: 'Nie udało się zgłosić problemu.' });
  }
});

// POST /api/orders/:id/request-return
app.post('/api/orders/:id/request-return', requireAuth(), writeApiRateLimiter, async (req, res) => {
  const orderId = String(req.params.id || '').trim();
  const type = req.body?.type === 'complaint' ? 'complaint' : 'return';
  const reason = String(req.body?.reason || '').trim();
  const description = String(req.body?.description || '').trim();
  if (!reason) {
    return res.status(400).json({ error: 'Podaj powód zwrotu lub reklamacji.' });
  }
  try {
    const order = await findOrderById(orderId);
    if (!order) {
      return res.status(404).json({ error: 'Zamówienie nie istnieje.' });
    }
    if (isOrderAwaitingPayment(order)) {
      return res.status(400).json({ error: 'Nie można zgłosić zwrotu dla nieopłaconego zamówienia.' });
    }
    const nowIso = new Date().toISOString();
    if (pool) {
      await pool.query(
        `UPDATE orders SET
           return_status = 'requested',
           return_type = $1,
           return_reason = $2,
           return_description = $3,
           return_created_at = NOW(),
           return_updated_at = NOW(),
           settlement_status = CASE WHEN settlement_status = 'refunded' THEN 'refunded' ELSE 'on_hold' END,
           updated_at = NOW()
         WHERE id = $4`,
        [type, reason, description, orderId]
      );
    } else {
      order.returnStatus = 'requested';
      order.returnType = type;
      order.returnReason = reason;
      order.returnDescription = description;
      order.returnCreatedAt = nowIso;
      order.returnUpdatedAt = nowIso;
      if (order.settlementStatus !== 'refunded') order.settlementStatus = 'on_hold';
      order.updatedAt = nowIso;
    }

    const updatedOrder = await findOrderById(orderId);
    const label = type === 'complaint' ? 'reklamację' : 'zwrot';
    const sellerEmails = await resolveSellerEmailsForOrder(order);
    for (const sEmail of sellerEmails) {
      await createSystemNotification({
        targetEmail: sEmail,
        title: `↩️ Nowe zgłoszenie (${label}) – ${orderId}`,
        message: `Kupujący ${order.buyerName} rozpoczął ${label}: „${reason}”${description ? ` – ${description}` : ''}. Zarządzaj zgłoszeniem w Panelu Sprzedawcy.`,
        type: 'warning',
      });
    }
    return res.json({ success: true, order: updatedOrder });
  } catch (err) {
    console.error('Error requesting return:', err.message);
    return res.status(500).json({ error: 'Nie udało się wysłać zgłoszenia zwrotu/reklamacji.' });
  }
});

// POST /api/orders/:id/manage-return
app.post('/api/orders/:id/manage-return', requireAuth(), writeApiRateLimiter, async (req, res) => {
  const orderId = String(req.params.id || '').trim();
  const action = String(req.body?.action || '').trim();
  const note = String(req.body?.note || '').trim();
  if (!['approve', 'reject', 'complete', 'resolve_issue'].includes(action)) {
    return res.status(400).json({ error: 'Nieprawidłowa akcja.' });
  }
  try {
    const order = await findOrderById(orderId);
    if (!order) {
      return res.status(404).json({ error: 'Zamówienie nie istnieje.' });
    }
    const nowIso = new Date().toISOString();
    let notifTitle = 'Aktualizacja zgłoszenia';
    let notifMsg = '';

    if (action === 'resolve_issue') {
      const nextSettlement =
        order.returnStatus === 'requested' || order.returnStatus === 'approved'
          ? 'on_hold'
          : (order.status === 'completed' ? 'settled' : 'pending');
      if (pool) {
        await pool.query(
          `UPDATE orders SET
             issue_status = 'resolved',
             return_resolution_note = COALESCE(NULLIF($1, ''), return_resolution_note),
             settlement_status = $2,
             updated_at = NOW()
           WHERE id = $3`,
          [note, nextSettlement, orderId]
        );
      } else {
        order.issueStatus = 'resolved';
        if (note) order.returnResolutionNote = note;
        order.settlementStatus = nextSettlement;
        order.updatedAt = nowIso;
      }
      notifTitle = '✅ Problem rozwiązany przez sprzedawcę';
      notifMsg = `Sprzedawca oznaczył zgłoszony problem przy zamówieniu ${orderId} jako rozwiązany.${note ? ` Komentarz: ${note}` : ''}`;
    } else {
      const nextReturnStatus =
        action === 'approve' ? 'approved' : (action === 'reject' ? 'rejected' : 'completed');
      let nextPaymentStatus = order.paymentStatus;
      let nextSettlement = order.settlementStatus;

      let stripeRefundId = order.stripeRefundId || null;
      if (action === 'complete') {
        if (stripe && order.stripePaymentIntentId && !stripeRefundId) {
          const refund = await stripe.refunds.create({
            payment_intent: order.stripePaymentIntentId,
            metadata: { orderId: order.id },
          });
          stripeRefundId = refund.id;
        }
        nextPaymentStatus = 'refunded';
        nextSettlement = 'refunded';
      } else if (action === 'reject') {
        nextSettlement = order.status === 'completed' ? 'settled' : 'pending';
      }

      if (pool) {
        await pool.query(
          `UPDATE orders SET
             return_status = $1,
             return_resolution_note = COALESCE(NULLIF($2, ''), return_resolution_note),
             payment_status = $3,
             settlement_status = $4,
             stripe_refund_id = COALESCE($5, stripe_refund_id),
             return_updated_at = NOW(),
             updated_at = NOW()
           WHERE id = $6`,
          [nextReturnStatus, note, nextPaymentStatus, nextSettlement, stripeRefundId, orderId]
        );
      } else {
        order.returnStatus = nextReturnStatus;
        if (note) order.returnResolutionNote = note;
        order.paymentStatus = nextPaymentStatus;
        order.settlementStatus = nextSettlement;
        if (stripeRefundId) order.stripeRefundId = stripeRefundId;
        order.returnUpdatedAt = nowIso;
        order.updatedAt = nowIso;
      }

      if (action === 'approve') {
        notifTitle = '↩️ Zwrot / reklamacja zaakceptowana';
        notifMsg = `Sprzedawca zaakceptował Twoje zgłoszenie dla zamówienia ${orderId}.${note ? ` Wiadomość: ${note}` : ''}`;
      } else if (action === 'reject') {
        notifTitle = '❌ Zwrot / reklamacja odrzucona';
        notifMsg = `Sprzedawca odrzucił zgłoszenie dla zamówienia ${orderId}.${note ? ` Uzasadnienie: ${note}` : ''}`;
      } else {
        notifTitle = '💸 Zwrot środków zrealizowany';
        notifMsg = `Zwrot dla zamówienia ${orderId} został zakończony, a środki zostały zwrócone.${note ? ` Notatka: ${note}` : ''}`;
      }
    }

    const updatedOrder = await findOrderById(orderId);
    await createSystemNotification({
      targetEmail: order.buyerEmail,
      title: notifTitle,
      message: notifMsg,
      type: action === 'reject' ? 'warning' : 'success',
    });

    return res.json({ success: true, order: updatedOrder });
  } catch (err) {
    console.error('Error managing return:', err.message);
    return res.status(500).json({ error: 'Nie udało się zaktualizować zgłoszenia.' });
  }
});

// POST /api/orders/clear-seller — ukrycie/wyczyszczenie sekcji w panelu sprzedawcy
app.post('/api/orders/clear-seller', requireAuth(), writeApiRateLimiter, async (req, res) => {
  const sellerId = String(req.body?.sellerId || '').trim();
  const scope = String(req.body?.scope || '').trim();
  if (!sellerId) {
    return res.status(400).json({ error: 'Brak identyfikatora sprzedawcy.' });
  }
  const columnMap = {
    orders: 'seller_order_cleared',
    disputes: 'seller_dispute_cleared',
    settlements: 'seller_settlement_cleared',
  };
  const fieldMap = {
    orders: 'sellerOrderCleared',
    disputes: 'sellerDisputeCleared',
    settlements: 'sellerSettlementCleared',
  };
  const column = columnMap[scope];
  const field = fieldMap[scope];
  if (!column || !field) {
    return res.status(400).json({ error: 'Nieprawidłowy zakres czyszczenia.' });
  }

  try {
    if (pool) {
      await pool.query(
        `UPDATE orders
         SET ${column} = true, updated_at = NOW()
         WHERE EXISTS (
           SELECT 1 FROM jsonb_array_elements(items_json) AS elem
           WHERE elem->>'sellerId' = $1
         )`,
        [sellerId]
      );
    } else {
      const nowIso = new Date().toISOString();
      for (const order of inMemoryOrders) {
        if (Array.isArray(order.items) && order.items.some(it => it.sellerId === sellerId)) {
          order[field] = true;
          order.updatedAt = nowIso;
        }
      }
    }
    return res.json({ success: true });
  } catch (err) {
    console.error('Error clearing seller section:', err.message);
    return res.status(500).json({ error: 'Nie udało się wyczyścić danych sprzedawcy.' });
  }
});

async function notifySellerFollowers(listing) {
  const sellerId = String(listing?.sellerId || '').trim();
  if (!sellerId || sellerId === 'unknown') return;

  const sellerName = String(listing?.sellerName || 'Sprzedawca').trim();
  const bookTitle = String(listing?.book?.title || 'Nowa książka').trim();
  const priceLabel = listing?.price != null
    ? `${Number(listing.price).toFixed(0)} zł`
    : (listing?.type === 'exchange' ? 'Wymiana' : 'Nowa oferta');
  const title = `Nowa oferta od ${sellerName}`;
  const message = `${sellerName} dodał nową książkę: „${bookTitle}” (${priceLabel}).`;

  if (pool) {
    const { rows } = await pool.query(
      `SELECT follower_email
       FROM seller_follows
       WHERE seller_id = $1 AND follower_id <> $1`,
      [sellerId]
    );
    for (const row of rows) {
      const targetEmail = String(row.follower_email || '').trim().toLowerCase();
      if (!targetEmail) continue;
      const notifId = `notif_${Date.now()}_${Math.random().toString(36).slice(2, 7)}`;
      await pool.query(
        `INSERT INTO notifications (id, target_email, title, message, type, sender_email, listing_id)
         VALUES ($1, $2, $3, $4, $5, $6, $7)`,
        [notifId, targetEmail, title, message, 'new_listing', 'system@czytella.pl', listing.id]
      );
      dispatchPushNotification({
        targetEmail,
        title,
        message,
        type: 'info',
        data: {
          notificationId: notifId,
          listingId: String(listing.id),
          sellerId,
        },
      });
    }
    return;
  }

  const followers = inMemorySellerFollows.filter(
    f => f.sellerId === sellerId && f.followerId !== sellerId
  );
  for (const follower of followers) {
    const targetEmail = String(follower.followerEmail || '').trim().toLowerCase();
    if (!targetEmail) continue;
    const notifId = `notif_${Date.now()}_${Math.random().toString(36).slice(2, 7)}`;
    inMemoryNotifications.unshift({
      id: notifId,
      targetEmail,
      title,
      message,
      type: 'new_listing',
      senderEmail: 'system@czytella.pl',
      listingId: listing.id,
      createdAt: new Date().toISOString(),
      isRead: false,
    });
    dispatchPushNotification({
      targetEmail,
      title,
      message,
      type: 'info',
      data: {
        notificationId: notifId,
        listingId: String(listing.id),
        sellerId,
      },
    });
  }
}

// GET /api/sellers/following?userId=...
app.get('/api/sellers/following', requireAuth(), async (req, res) => {
  const userId = String(req.query.userId || '').trim();
  if (!userId) {
    return res.status(400).json({ error: 'Brak identyfikatora użytkownika.' });
  }

  try {
    if (pool) {
      const { rows } = await pool.query(
        `SELECT sf.seller_id, sf.seller_name, sf.created_at, u.avatar_url AS seller_avatar_url
         FROM seller_follows sf
         LEFT JOIN users u ON u.id = sf.seller_id
         WHERE sf.follower_id = $1
         ORDER BY sf.created_at DESC`,
        [userId]
      );
      return res.json({
        following: rows.map(r => ({
          sellerId: r.seller_id,
          sellerName: r.seller_name,
          sellerAvatarUrl: r.seller_avatar_url || null,
          followedAt: r.created_at,
        })),
      });
    }

    const list = inMemorySellerFollows
      .filter(f => f.followerId === userId)
      .map(f => {
        const sellerUser = Object.values(inMemoryUsers).find(u => u.id === f.sellerId);
        return {
          sellerId: f.sellerId,
          sellerName: f.sellerName,
          sellerAvatarUrl: sellerUser?.avatarUrl || null,
          followedAt: f.createdAt,
        };
      });
    return res.json({ following: list });
  } catch (err) {
    console.error('Error fetching followed sellers:', err.message);
    return res.status(500).json({ error: 'Nie udało się pobrać obserwowanych sprzedawców.' });
  }
});

// GET /api/sellers/:sellerId/follow-status?userId=...
app.get('/api/sellers/:sellerId/follow-status', async (req, res) => {
  const sellerId = String(req.params.sellerId || '').trim();
  const userId = String(req.query.userId || '').trim();
  if (!sellerId) {
    return res.status(400).json({ error: 'Brak identyfikatora sprzedawcy.' });
  }

  try {
    if (pool) {
      const countRes = await pool.query(
        'SELECT COUNT(*)::int AS cnt FROM seller_follows WHERE seller_id = $1',
        [sellerId]
      );
      let isFollowing = false;
      if (userId) {
        const checkRes = await pool.query(
          'SELECT 1 FROM seller_follows WHERE seller_id = $1 AND follower_id = $2 LIMIT 1',
          [sellerId, userId]
        );
        isFollowing = checkRes.rows.length > 0;
      }
      return res.json({
        isFollowing,
        followersCount: Number(countRes.rows[0]?.cnt || 0),
      });
    }

    const followersCount = inMemorySellerFollows.filter(f => f.sellerId === sellerId).length;
    const isFollowing = userId
      ? inMemorySellerFollows.some(f => f.sellerId === sellerId && f.followerId === userId)
      : false;
    return res.json({ isFollowing, followersCount });
  } catch (err) {
    console.error('Error checking seller follow status:', err.message);
    return res.status(500).json({ error: 'Błąd sprawdzania statusu obserwacji.' });
  }
});

// POST /api/sellers/:sellerId/follow
app.post('/api/sellers/:sellerId/follow', requireAuth(), writeApiRateLimiter, async (req, res) => {
  const sellerId = String(req.params.sellerId || '').trim();
  const userId = String(req.body?.userId || '').trim();
  const userEmail = String(req.body?.userEmail || '').trim().toLowerCase();
  const sellerName = String(req.body?.sellerName || '').trim();

  if (!sellerId) {
    return res.status(400).json({ error: 'Brak identyfikatora sprzedawcy.' });
  }
  if (!userId || !userEmail) {
    return res.status(400).json({ error: 'Wymagane zalogowanie, aby obserwować sprzedawcę.' });
  }
  if (userId === sellerId) {
    return res.status(400).json({ error: 'Nie możesz obserwować własnego konta.' });
  }

  try {
    if (pool) {
      const existing = await pool.query(
        'SELECT 1 FROM seller_follows WHERE follower_id = $1 AND seller_id = $2 LIMIT 1',
        [userId, sellerId]
      );
      let isFollowing;
      if (existing.rows.length > 0) {
        await pool.query(
          'DELETE FROM seller_follows WHERE follower_id = $1 AND seller_id = $2',
          [userId, sellerId]
        );
        isFollowing = false;
      } else {
        await pool.query(
          `INSERT INTO seller_follows (follower_id, follower_email, seller_id, seller_name)
           VALUES ($1, $2, $3, $4)
           ON CONFLICT (follower_id, seller_id) DO UPDATE SET
             follower_email = EXCLUDED.follower_email,
             seller_name = EXCLUDED.seller_name`,
          [userId, userEmail, sellerId, sellerName || 'Sprzedawca']
        );
        isFollowing = true;
      }
      const countRes = await pool.query(
        'SELECT COUNT(*)::int AS cnt FROM seller_follows WHERE seller_id = $1',
        [sellerId]
      );
      return res.json({
        success: true,
        isFollowing,
        followersCount: Number(countRes.rows[0]?.cnt || 0),
      });
    }

    const idx = inMemorySellerFollows.findIndex(
      f => f.followerId === userId && f.sellerId === sellerId
    );
    let isFollowing;
    if (idx !== -1) {
      inMemorySellerFollows.splice(idx, 1);
      isFollowing = false;
    } else {
      inMemorySellerFollows.unshift({
        followerId: userId,
        followerEmail: userEmail,
        sellerId,
        sellerName: sellerName || 'Sprzedawca',
        createdAt: new Date().toISOString(),
      });
      isFollowing = true;
    }
    const followersCount = inMemorySellerFollows.filter(f => f.sellerId === sellerId).length;
    return res.json({ success: true, isFollowing, followersCount });
  } catch (err) {
    console.error('Error toggling seller follow:', err.message);
    return res.status(500).json({ error: 'Nie udało się zaktualizować obserwacji sprzedawcy.' });
  }
});

// GET /api/sellers/:sellerId/reviews — publiczny podgląd opinii i średniej oceny sprzedawcy
app.get('/api/sellers/:sellerId/reviews', async (req, res) => {
  const sellerId = String(req.params.sellerId || '').trim();
  if (!sellerId) {
    return res.status(400).json({ error: 'Brak identyfikatora sprzedawcy.' });
  }

  try {
    if (pool) {
      const { rows } = await pool.query(
        `SELECT id, seller_id, reviewer_id, reviewer_name, rating, comment, listing_id, created_at, updated_at
         FROM seller_reviews
         WHERE seller_id = $1
         ORDER BY updated_at DESC, created_at DESC`,
        [sellerId]
      );
      const reviews = rows.map(r => ({
        id: r.id,
        sellerId: r.seller_id,
        reviewerId: r.reviewer_id,
        reviewerName: r.reviewer_name,
        rating: Number(r.rating),
        comment: r.comment || '',
        listingId: r.listing_id || null,
        createdAt: r.created_at,
        updatedAt: r.updated_at,
      }));
      const stats = computeSellerRatingStats(reviews, 5.0);
      return res.json({
        reviews,
        averageRating: stats.averageRating,
        reviewCount: stats.reviewCount,
      });
    }

    const reviews = inMemorySellerReviews
      .filter(r => r.sellerId === sellerId)
      .sort((a, b) => new Date(b.updatedAt || b.createdAt) - new Date(a.updatedAt || a.createdAt))
      .map(r => ({
        id: r.id,
        sellerId: r.sellerId,
        reviewerId: r.reviewerId,
        reviewerName: r.reviewerName,
        rating: Number(r.rating),
        comment: r.comment || '',
        listingId: r.listingId || null,
        createdAt: r.createdAt,
        updatedAt: r.updatedAt,
      }));
    const stats = computeSellerRatingStats(reviews, 5.0);
    return res.json({
      reviews,
      averageRating: stats.averageRating,
      reviewCount: stats.reviewCount,
    });
  } catch (err) {
    console.error('Error fetching seller reviews:', err.message);
    return res.status(500).json({ error: 'Nie udało się pobrać opinii o sprzedawcy.' });
  }
});

// POST /api/sellers/:sellerId/reviews — dodanie lub aktualizacja oceny i komentarza (tylko zarejestrowani użytkownicy)
app.post('/api/sellers/:sellerId/reviews', requireAuth(), writeApiRateLimiter, async (req, res) => {
  const sellerId = String(req.params.sellerId || '').trim();
  const reviewerId = String(req.body?.reviewerId || '').trim();
  const reviewerEmail = String(req.body?.reviewerEmail || '').trim().toLowerCase();
  const reviewerNameInput = String(req.body?.reviewerName || '').trim();
  const listingId = req.body?.listingId ? String(req.body.listingId).trim() : null;

  const validation = validateSellerReviewInput({
    sellerId,
    reviewerId,
    rating: req.body?.rating,
    comment: req.body?.comment,
  });
  if (!validation.ok) {
    return res.status(reviewerId ? 400 : 401).json({ error: validation.error });
  }

  try {
    let verifiedReviewer = null;
    if (pool) {
      const uRes = await pool.query(
        `SELECT id, email, name, is_blocked
         FROM users
         WHERE id = $1 OR ($2 <> '' AND LOWER(email) = $2)
         LIMIT 1`,
        [reviewerId, reviewerEmail]
      );
      if (uRes.rows.length > 0) {
        const u = uRes.rows[0];
        if (u.is_blocked) {
          return res.status(403).json({ error: 'Twoje konto jest zablokowane i nie może dodawać opinii.' });
        }
        verifiedReviewer = {
          id: u.id,
          email: u.email,
          name: u.name || reviewerNameInput || 'Czytelnik',
        };
      }
    } else {
      const found = Object.values(inMemoryUsers).find(
        u => u.id === reviewerId || (reviewerEmail && String(u.email || '').toLowerCase() === reviewerEmail)
      );
      if (found) {
        if (found.isBlocked) {
          return res.status(403).json({ error: 'Twoje konto jest zablokowane i nie może dodawać opinii.' });
        }
        verifiedReviewer = {
          id: found.id,
          email: found.email,
          name: found.name || reviewerNameInput || 'Czytelnik',
        };
      }
    }

    if (!verifiedReviewer) {
      return res.status(401).json({
        error: 'Tylko zarejestrowani użytkownicy mogą wystawiać oceny i komentarze.',
      });
    }

    if (verifiedReviewer.id === sellerId) {
      return res.status(400).json({ error: 'Nie możesz ocenić własnego konta.' });
    }

    const nowIso = new Date().toISOString();
    const reviewId = `rev_${Date.now()}_${Math.random().toString(36).slice(2, 6)}`;
    let savedReview;
    let stats;

    if (pool) {
      const upsertRes = await pool.query(
        `INSERT INTO seller_reviews (
           id, seller_id, reviewer_id, reviewer_name, reviewer_email, rating, comment, listing_id, created_at, updated_at
         ) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, NOW(), NOW())
         ON CONFLICT (seller_id, reviewer_id) DO UPDATE SET
           reviewer_name = EXCLUDED.reviewer_name,
           reviewer_email = EXCLUDED.reviewer_email,
           rating = EXCLUDED.rating,
           comment = EXCLUDED.comment,
           listing_id = COALESCE(EXCLUDED.listing_id, seller_reviews.listing_id),
           updated_at = NOW()
         RETURNING id, seller_id, reviewer_id, reviewer_name, rating, comment, listing_id, created_at, updated_at`,
        [
          reviewId,
          sellerId,
          verifiedReviewer.id,
          verifiedReviewer.name,
          verifiedReviewer.email,
          validation.rating,
          validation.comment,
          listingId,
        ]
      );
      const r = upsertRes.rows[0];
      savedReview = {
        id: r.id,
        sellerId: r.seller_id,
        reviewerId: r.reviewer_id,
        reviewerName: r.reviewer_name,
        rating: Number(r.rating),
        comment: r.comment,
        listingId: r.listing_id || null,
        createdAt: r.created_at,
        updatedAt: r.updated_at,
      };

      const allRes = await pool.query(
        'SELECT rating FROM seller_reviews WHERE seller_id = $1',
        [sellerId]
      );
      stats = computeSellerRatingStats(allRes.rows, 5.0);

      await pool.query(
        `UPDATE users
         SET rating = $1,
             raw_json = jsonb_set(COALESCE(raw_json, '{}'::jsonb), '{rating}', to_jsonb($1::numeric)),
             updated_at = NOW()
         WHERE id = $2`,
        [stats.averageRating, sellerId]
      );
      await pool.query(
        `UPDATE listings
         SET seller_rating = $1,
             raw_json = jsonb_set(COALESCE(raw_json, '{}'::jsonb), '{sellerRating}', to_jsonb($1::numeric))
         WHERE seller_id = $2`,
        [stats.averageRating, sellerId]
      );
    } else {
      const existingIdx = inMemorySellerReviews.findIndex(
        r => r.sellerId === sellerId && r.reviewerId === verifiedReviewer.id
      );
      if (existingIdx !== -1) {
        inMemorySellerReviews[existingIdx] = {
          ...inMemorySellerReviews[existingIdx],
          reviewerName: verifiedReviewer.name,
          reviewerEmail: verifiedReviewer.email,
          rating: validation.rating,
          comment: validation.comment,
          listingId: listingId || inMemorySellerReviews[existingIdx].listingId,
          updatedAt: nowIso,
        };
        savedReview = inMemorySellerReviews[existingIdx];
      } else {
        savedReview = {
          id: reviewId,
          sellerId,
          reviewerId: verifiedReviewer.id,
          reviewerName: verifiedReviewer.name,
          reviewerEmail: verifiedReviewer.email,
          rating: validation.rating,
          comment: validation.comment,
          listingId,
          createdAt: nowIso,
          updatedAt: nowIso,
        };
        inMemorySellerReviews.unshift(savedReview);
      }

      const sellerReviews = inMemorySellerReviews.filter(r => r.sellerId === sellerId);
      stats = computeSellerRatingStats(sellerReviews, 5.0);

      for (const emailKey of Object.keys(inMemoryUsers)) {
        if (inMemoryUsers[emailKey].id === sellerId) {
          inMemoryUsers[emailKey].rating = stats.averageRating;
        }
      }
      inMemoryListings = inMemoryListings.map(l =>
        l.sellerId === sellerId ? { ...l, sellerRating: stats.averageRating } : l
      );
    }

    return res.status(201).json({
      success: true,
      review: {
        id: savedReview.id,
        sellerId: savedReview.sellerId,
        reviewerId: savedReview.reviewerId,
        reviewerName: savedReview.reviewerName,
        rating: savedReview.rating,
        comment: savedReview.comment,
        listingId: savedReview.listingId || null,
        createdAt: savedReview.createdAt,
        updatedAt: savedReview.updatedAt,
      },
      averageRating: stats.averageRating,
      reviewCount: stats.reviewCount,
    });
  } catch (err) {
    console.error('Error saving seller review:', err.message);
    return res.status(500).json({ error: 'Nie udało się zapisać opinii o sprzedawcy.' });
  }
});

// ── Book Discussions & Reader Rankings Endpoints ────────────────────────────

// GET /api/books/discussions/topics?q=...
app.get('/api/books/discussions/topics', async (req, res) => {
  const query = String(req.query.q || '').trim().toLowerCase();
  try {
    if (pool) {
      const { rows } = await pool.query(
        `WITH stats AS (
           SELECT
             book_key,
             COUNT(*)::int AS comment_count,
             MAX(created_at) AS last_activity_at
           FROM book_discussions
           GROUP BY book_key
         ),
         latest AS (
           SELECT DISTINCT ON (book_key)
             book_key,
             book_title,
             book_author,
             book_isbn,
             book_cover_url,
             comment AS last_comment,
             user_name AS last_user_name,
             created_at
           FROM book_discussions
           ORDER BY book_key, created_at DESC
         )
         SELECT
           s.book_key,
           l.book_title,
           l.book_author,
           l.book_isbn,
           l.book_cover_url,
           s.comment_count,
           s.last_activity_at,
           l.last_comment,
           l.last_user_name
         FROM stats s
         JOIN latest l ON l.book_key = s.book_key
         ORDER BY s.last_activity_at DESC
         LIMIT 100`
      );
      let topics = rows.map(r => ({
        bookKey: r.book_key,
        bookTitle: r.book_title,
        bookAuthor: r.book_author || '',
        bookIsbn: r.book_isbn || '',
        bookCoverUrl: r.book_cover_url || null,
        commentCount: r.comment_count || 0,
        lastActivityAt: r.last_activity_at,
        lastCommentSnippet: String(r.last_comment || '').slice(0, 140),
        lastUserName: r.last_user_name || 'Czytelnik',
      }));
      if (query) {
        topics = topics.filter(t =>
          t.bookTitle.toLowerCase().includes(query) ||
          t.bookAuthor.toLowerCase().includes(query) ||
          t.bookIsbn.toLowerCase().includes(query)
        );
      }
      return res.json({ topics });
    }

    const grouped = new Map();
    for (const item of inMemoryBookDiscussions) {
      const existing = grouped.get(item.bookKey);
      if (!existing) {
        grouped.set(item.bookKey, {
          bookKey: item.bookKey,
          bookTitle: item.bookTitle,
          bookAuthor: item.bookAuthor || '',
          bookIsbn: item.bookIsbn || '',
          bookCoverUrl: item.bookCoverUrl || null,
          commentCount: 1,
          lastActivityAt: item.createdAt,
          lastCommentSnippet: String(item.comment || '').slice(0, 140),
          lastUserName: item.userName || 'Czytelnik',
        });
      } else {
        existing.commentCount += 1;
        if (new Date(item.createdAt) > new Date(existing.lastActivityAt)) {
          existing.lastActivityAt = item.createdAt;
          existing.lastCommentSnippet = String(item.comment || '').slice(0, 140);
          existing.lastUserName = item.userName || 'Czytelnik';
          if (item.bookCoverUrl) existing.bookCoverUrl = item.bookCoverUrl;
        }
      }
    }
    let topics = Array.from(grouped.values()).sort(
      (a, b) => new Date(b.lastActivityAt) - new Date(a.lastActivityAt)
    );
    if (query) {
      topics = topics.filter(t =>
        t.bookTitle.toLowerCase().includes(query) ||
        t.bookAuthor.toLowerCase().includes(query) ||
        t.bookIsbn.toLowerCase().includes(query)
      );
    }
    return res.json({ topics });
  } catch (err) {
    console.error('Error fetching book discussion topics:', err.message);
    return res.status(500).json({ error: 'Nie udało się pobrać listy dyskusji.' });
  }
});

// GET /api/books/discussions?bookKey=...&userId=...
app.get('/api/books/discussions', async (req, res) => {
  const bookKey = String(req.query.bookKey || '').trim();
  const viewerId = String(req.query.userId || '').trim();
  if (!bookKey) {
    return res.status(400).json({ error: 'Brak identyfikatora książki (bookKey).' });
  }

  try {
    if (pool) {
      const { rows } = await pool.query(
        `SELECT
           d.id, d.book_key, d.book_title, d.book_author, d.book_isbn, d.book_cover_url,
           d.user_id, d.user_name, u.avatar_url AS user_avatar_url,
           d.comment, d.parent_id, d.liked_by_json, d.created_at, d.updated_at
         FROM book_discussions d
         LEFT JOIN users u ON u.id = d.user_id
         WHERE d.book_key = $1
         ORDER BY d.created_at ASC`,
        [bookKey]
      );
      const comments = rows.map(r => {
        const likedBy = Array.isArray(r.liked_by_json) ? r.liked_by_json : [];
        return {
          id: r.id,
          bookKey: r.book_key,
          bookTitle: r.book_title,
          bookAuthor: r.book_author || '',
          bookIsbn: r.book_isbn || '',
          bookCoverUrl: r.book_cover_url || null,
          userId: r.user_id,
          userName: r.user_name || 'Czytelnik',
          userAvatarUrl: r.user_avatar_url || null,
          comment: r.comment,
          parentId: r.parent_id || null,
          likesCount: likedBy.length,
          likedByUser: viewerId ? likedBy.includes(viewerId) : false,
          createdAt: r.created_at,
          updatedAt: r.updated_at,
        };
      });
      return res.json({ comments });
    }

    const comments = inMemoryBookDiscussions
      .filter(c => c.bookKey === bookKey)
      .sort((a, b) => new Date(a.createdAt) - new Date(b.createdAt))
      .map(c => {
        const userObj = Object.values(inMemoryUsers).find(u => u.id === c.userId);
        const likedBy = Array.isArray(c.likedBy) ? c.likedBy : [];
        return {
          id: c.id,
          bookKey: c.bookKey,
          bookTitle: c.bookTitle,
          bookAuthor: c.bookAuthor || '',
          bookIsbn: c.bookIsbn || '',
          bookCoverUrl: c.bookCoverUrl || null,
          userId: c.userId,
          userName: c.userName || 'Czytelnik',
          userAvatarUrl: userObj?.avatarUrl || null,
          comment: c.comment,
          parentId: c.parentId || null,
          likesCount: likedBy.length,
          likedByUser: viewerId ? likedBy.includes(viewerId) : false,
          createdAt: c.createdAt,
          updatedAt: c.updatedAt,
        };
      });
    return res.json({ comments });
  } catch (err) {
    console.error('Error fetching book discussions:', err.message);
    return res.status(500).json({ error: 'Nie udało się pobrać komentarzy o książce.' });
  }
});

// POST /api/books/discussions
app.post('/api/books/discussions', requireAuth(), writeApiRateLimiter, async (req, res) => {
  const bookKey = String(req.body?.bookKey || '').trim();
  const bookTitle = String(req.body?.bookTitle || '').trim();
  const bookAuthor = String(req.body?.bookAuthor || '').trim();
  const bookIsbn = String(req.body?.bookIsbn || '').trim();
  const bookCoverUrl = req.body?.bookCoverUrl ? String(req.body.bookCoverUrl).trim() : null;
  const userId = String(req.body?.userId || '').trim();
  const userEmail = String(req.body?.userEmail || '').trim().toLowerCase();
  const userNameInput = String(req.body?.userName || '').trim();
  const comment = String(req.body?.comment || '').trim();
  const parentId = req.body?.parentId ? String(req.body.parentId).trim() : null;

  if (!bookKey || !bookTitle) {
    return res.status(400).json({ error: 'Wymagany identyfikator i tytuł książki.' });
  }
  if (!userId) {
    return res.status(401).json({ error: 'Zaloguj się, aby dodać komentarz.' });
  }
  if (!comment || comment.length < 2) {
    return res.status(400).json({ error: 'Komentarz nie może być pusty.' });
  }
  if (comment.length > 1500) {
    return res.status(400).json({ error: 'Komentarz może mieć maksymalnie 1500 znaków.' });
  }

  try {
    let verifiedUser = null;
    if (pool) {
      const userRes = await pool.query(
        'SELECT id, name, email, avatar_url, is_blocked FROM users WHERE id = $1 OR LOWER(email) = $2 LIMIT 1',
        [userId, userEmail]
      );
      if (userRes.rows.length > 0) {
        const u = userRes.rows[0];
        if (u.is_blocked) {
          return res.status(403).json({ error: 'Twoje konto zostało zablokowane.' });
        }
        verifiedUser = {
          id: u.id,
          name: u.name || userNameInput || 'Czytelnik',
          email: u.email || userEmail,
          avatarUrl: u.avatar_url || null,
        };
      }
    } else {
      const found = Object.values(inMemoryUsers).find(
        u => u.id === userId || (userEmail && String(u.email || '').toLowerCase() === userEmail)
      );
      if (found) {
        if (found.isBlocked) {
          return res.status(403).json({ error: 'Twoje konto zostało zablokowane.' });
        }
        verifiedUser = {
          id: found.id,
          name: found.name || userNameInput || 'Czytelnik',
          email: found.email || userEmail,
          avatarUrl: found.avatarUrl || null,
        };
      }
    }

    if (!verifiedUser) {
      verifiedUser = {
        id: userId,
        name: userNameInput || 'Czytelnik',
        email: userEmail,
        avatarUrl: null,
      };
    }

    const id = `disc_${Date.now()}_${Math.random().toString(36).slice(2, 7)}`;
    const nowIso = new Date().toISOString();

    if (pool) {
      const { rows } = await pool.query(
        `INSERT INTO book_discussions (
           id, book_key, book_title, book_author, book_isbn, book_cover_url,
           user_id, user_name, user_email, comment, parent_id, liked_by_json, created_at, updated_at
         ) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, '[]'::jsonb, NOW(), NOW())
         RETURNING id, book_key, book_title, book_author, book_isbn, book_cover_url,
                   user_id, user_name, comment, parent_id, liked_by_json, created_at, updated_at`,
        [
          id,
          bookKey,
          bookTitle.slice(0, 300),
          bookAuthor.slice(0, 240),
          bookIsbn.slice(0, 64),
          bookCoverUrl,
          verifiedUser.id,
          verifiedUser.name.slice(0, 120),
          verifiedUser.email.slice(0, 180),
          comment,
          parentId,
        ]
      );
      const r = rows[0];
      return res.status(201).json({
        comment: {
          id: r.id,
          bookKey: r.book_key,
          bookTitle: r.book_title,
          bookAuthor: r.book_author || '',
          bookIsbn: r.book_isbn || '',
          bookCoverUrl: r.book_cover_url || null,
          userId: r.user_id,
          userName: r.user_name,
          userAvatarUrl: verifiedUser.avatarUrl,
          comment: r.comment,
          parentId: r.parent_id || null,
          likesCount: 0,
          likedByUser: false,
          createdAt: r.created_at,
          updatedAt: r.updated_at,
        },
      });
    }

    const saved = {
      id,
      bookKey,
      bookTitle: bookTitle.slice(0, 300),
      bookAuthor: bookAuthor.slice(0, 240),
      bookIsbn: bookIsbn.slice(0, 64),
      bookCoverUrl,
      userId: verifiedUser.id,
      userName: verifiedUser.name.slice(0, 120),
      userEmail: verifiedUser.email,
      comment,
      parentId,
      likedBy: [],
      createdAt: nowIso,
      updatedAt: nowIso,
    };
    inMemoryBookDiscussions.push(saved);
    return res.status(201).json({
      comment: {
        ...saved,
        userAvatarUrl: verifiedUser.avatarUrl,
        likesCount: 0,
        likedByUser: false,
      },
    });
  } catch (err) {
    console.error('Error saving book discussion comment:', err.message);
    return res.status(500).json({ error: 'Nie udało się dodać komentarza.' });
  }
});

// POST /api/books/discussions/:commentId/like
app.post('/api/books/discussions/:commentId/like', requireAuth(), writeApiRateLimiter, async (req, res) => {
  const commentId = String(req.params.commentId || '').trim();
  const userId = String(req.body?.userId || '').trim();
  if (!commentId || !userId) {
    return res.status(400).json({ error: 'Wymagane commentId i userId.' });
  }

  try {
    if (pool) {
      const existing = await pool.query(
        'SELECT liked_by_json FROM book_discussions WHERE id = $1 LIMIT 1',
        [commentId]
      );
      if (existing.rows.length === 0) {
        return res.status(404).json({ error: 'Nie znaleziono komentarza.' });
      }
      const currentLikes = Array.isArray(existing.rows[0].liked_by_json)
        ? existing.rows[0].liked_by_json
        : [];
      const alreadyLiked = currentLikes.includes(userId);
      const nextLikes = alreadyLiked
        ? currentLikes.filter(id => id !== userId)
        : [...currentLikes, userId];

      await pool.query(
        'UPDATE book_discussions SET liked_by_json = $1::jsonb WHERE id = $2',
        [JSON.stringify(nextLikes), commentId]
      );
      return res.json({
        commentId,
        likesCount: nextLikes.length,
        likedByUser: !alreadyLiked,
      });
    }

    const found = inMemoryBookDiscussions.find(c => c.id === commentId);
    if (!found) {
      return res.status(404).json({ error: 'Nie znaleziono komentarza.' });
    }
    const likes = Array.isArray(found.likedBy) ? found.likedBy : [];
    const alreadyLiked = likes.includes(userId);
    found.likedBy = alreadyLiked
      ? likes.filter(id => id !== userId)
      : [...likes, userId];
    return res.json({
      commentId,
      likesCount: found.likedBy.length,
      likedByUser: !alreadyLiked,
    });
  } catch (err) {
    console.error('Error toggling discussion like:', err.message);
    return res.status(500).json({ error: 'Nie udało się zaktualizować polubienia.' });
  }
});

// DELETE /api/books/discussions/:commentId?userId=...&userEmail=...
app.delete('/api/books/discussions/:commentId', requireAuth(), writeApiRateLimiter, async (req, res) => {
  const commentId = String(req.params.commentId || '').trim();
  const userId = String(req.query.userId || req.body?.userId || '').trim();
  const userEmail = String(req.query.userEmail || req.body?.userEmail || '').trim().toLowerCase();
  if (!commentId || !userId) {
    return res.status(400).json({ error: 'Wymagane commentId i userId.' });
  }

  try {
    let isAdmin = checkIsSuperAdminEmail(userEmail);
    if (pool) {
      if (!isAdmin) {
        const uRes = await pool.query(
          'SELECT is_admin, email FROM users WHERE id = $1 LIMIT 1',
          [userId]
        );
        if (uRes.rows.length > 0) {
          isAdmin = Boolean(uRes.rows[0].is_admin) || checkIsSuperAdminEmail(uRes.rows[0].email);
        }
      }
      const existing = await pool.query(
        'SELECT user_id FROM book_discussions WHERE id = $1 LIMIT 1',
        [commentId]
      );
      if (existing.rows.length === 0) {
        return res.status(404).json({ error: 'Nie znaleziono komentarza.' });
      }
      if (existing.rows[0].user_id !== userId && !isAdmin) {
        return res.status(403).json({ error: 'Brak uprawnień do usunięcia komentarza.' });
      }
      await pool.query(
        'DELETE FROM book_discussions WHERE id = $1 OR parent_id = $1',
        [commentId]
      );
      return res.json({ deleted: true, commentId });
    }

    const found = inMemoryBookDiscussions.find(c => c.id === commentId);
    if (!found) {
      return res.status(404).json({ error: 'Nie znaleziono komentarza.' });
    }
    const memUser = Object.values(inMemoryUsers).find(u => u.id === userId);
    isAdmin = isAdmin || Boolean(memUser?.isAdmin) || checkIsSuperAdminEmail(memUser?.email);
    if (found.userId !== userId && !isAdmin) {
      return res.status(403).json({ error: 'Brak uprawnień do usunięcia komentarza.' });
    }
    inMemoryBookDiscussions = inMemoryBookDiscussions.filter(
      c => c.id !== commentId && c.parentId !== commentId
    );
    return res.json({ deleted: true, commentId });
  } catch (err) {
    console.error('Error deleting discussion comment:', err.message);
    return res.status(500).json({ error: 'Nie udało się usunąć komentarza.' });
  }
});

// GET /api/rankings/readers
app.get('/api/rankings/readers', async (req, res) => {
  try {
    const userStatsMap = new Map();
    const registerRealUser = (id, defaults = {}) => {
      if (!id) return null;
      if (!userStatsMap.has(id)) {
        userStatsMap.set(id, {
          userId: id,
          name: defaults.name || 'Czytelnik',
          city: defaults.city || '',
          avatarUrl: defaults.avatarUrl || null,
          rating: Number(defaults.rating || 5.0),
          completedExchanges: Number(defaults.completedExchanges || 0),
          listingsCount: 0,
          commentsCount: 0,
          likesReceived: 0,
          reviewsWrittenCount: 0,
          sellerReviewsReceivedCount: 0,
          sellerRatingSum: 0,
          ordersAsSellerCount: 0,
          ordersAsBuyerCount: 0,
        });
      }
      return userStatsMap.get(id);
    };

    if (pool) {
      const [usersRes, listingsRes, discRes, revRes, ordersRes] = await Promise.all([
        pool.query(
          `SELECT id, name, city, avatar_url, rating, completed_exchanges, is_blocked, is_verified
           FROM users
           WHERE COALESCE(is_blocked, false) = false
             AND is_verified = true`
        ),
        pool.query(
          `SELECT seller_id FROM listings`
        ),
        pool.query(
          `SELECT user_id, liked_by_json FROM book_discussions`
        ),
        pool.query(
          `SELECT seller_id, reviewer_id, rating FROM seller_reviews`
        ),
        pool.query(
          `SELECT buyer_id, items_json, status FROM orders`
        ),
      ]);

      for (const u of usersRes.rows) {
        registerRealUser(u.id, {
          name: u.name,
          city: u.city,
          avatarUrl: u.avatar_url,
          rating: u.rating,
          completedExchanges: u.completed_exchanges,
        });
      }

      for (const l of listingsRes.rows) {
        const entry = userStatsMap.get(l.seller_id);
        if (entry) entry.listingsCount += 1;
      }

      for (const d of discRes.rows) {
        const entry = userStatsMap.get(d.user_id);
        if (entry) {
          entry.commentsCount += 1;
          const likes = Array.isArray(d.liked_by_json) ? d.liked_by_json.length : 0;
          entry.likesReceived += likes;
        }
      }

      for (const r of revRes.rows) {
        const reviewer = userStatsMap.get(r.reviewer_id);
        if (reviewer) reviewer.reviewsWrittenCount += 1;
        const seller = userStatsMap.get(r.seller_id);
        if (seller) {
          seller.sellerReviewsReceivedCount += 1;
          seller.sellerRatingSum += Number(r.rating || 5);
        }
      }

      for (const o of ordersRes.rows) {
        const status = String(o.status || '').toLowerCase();
        if (status === 'cancelled' || status === 'returned') continue;
        if (o.buyer_id) {
          const buyer = userStatsMap.get(o.buyer_id);
          if (buyer) buyer.ordersAsBuyerCount += 1;
        }
        const items = Array.isArray(o.items_json) ? o.items_json : [];
        const sellerIdsInOrder = new Set(
          items.map(it => it && it.sellerId).filter(Boolean)
        );
        for (const sid of sellerIdsInOrder) {
          const seller = userStatsMap.get(sid);
          if (seller) seller.ordersAsSellerCount += 1;
        }
      }
    } else {
      for (const u of Object.values(inMemoryUsers)) {
        if (u.isBlocked || u.isVerified !== true) {
          continue;
        }
        registerRealUser(u.id, {
          name: u.name,
          city: u.city,
          avatarUrl: u.avatarUrl,
          rating: u.rating,
          completedExchanges: u.completedExchanges,
        });
      }
      for (const l of inMemoryListings) {
        const entry = userStatsMap.get(l.sellerId);
        if (entry) entry.listingsCount += 1;
      }
      for (const d of inMemoryBookDiscussions) {
        const entry = userStatsMap.get(d.userId);
        if (entry) {
          entry.commentsCount += 1;
          entry.likesReceived += Array.isArray(d.likedBy) ? d.likedBy.length : 0;
        }
      }
      for (const r of inMemorySellerReviews) {
        const reviewer = userStatsMap.get(r.reviewerId);
        if (reviewer) reviewer.reviewsWrittenCount += 1;
        const seller = userStatsMap.get(r.sellerId);
        if (seller) {
          seller.sellerReviewsReceivedCount += 1;
          seller.sellerRatingSum += Number(r.rating || 5);
        }
      }
      for (const o of inMemoryOrders) {
        const status = String(o.status || '').toLowerCase();
        if (status === 'cancelled' || status === 'returned') continue;
        if (o.buyerId) {
          const buyer = userStatsMap.get(o.buyerId);
          if (buyer) buyer.ordersAsBuyerCount += 1;
        }
        const items = Array.isArray(o.items) ? o.items : [];
        const sellerIdsInOrder = new Set(
          items.map(it => it && it.sellerId).filter(Boolean)
        );
        for (const sid of sellerIdsInOrder) {
          const seller = userStatsMap.get(sid);
          if (seller) seller.ordersAsSellerCount += 1;
        }
      }
    }

    const all = Array.from(userStatsMap.values()).map(u => {
      const effectiveCompleted = Math.max(u.completedExchanges, u.ordersAsSellerCount);
      const effectiveRating = u.sellerReviewsReceivedCount > 0
        ? Number((u.sellerRatingSum / u.sellerReviewsReceivedCount).toFixed(2))
        : Number((u.rating || 5.0).toFixed(2));
      const activityScore =
        u.commentsCount * 8 +
        u.likesReceived * 3 +
        u.reviewsWrittenCount * 10 +
        u.listingsCount * 5 +
        (effectiveCompleted + u.ordersAsBuyerCount) * 15;
      const reviewerScore =
        u.reviewsWrittenCount * 15 +
        u.commentsCount * 10 +
        u.likesReceived * 4;
      const sellerScore =
        effectiveCompleted * 20 +
        u.sellerReviewsReceivedCount * 12 +
        u.listingsCount * 4 +
        (u.sellerReviewsReceivedCount > 0 ? Math.round(effectiveRating * 5) : 0);

      return {
        userId: u.userId,
        name: u.name,
        city: u.city,
        avatarUrl: u.avatarUrl,
        rating: effectiveRating,
        completedExchanges: effectiveCompleted,
        listingsCount: u.listingsCount,
        commentsCount: u.commentsCount,
        likesReceived: u.likesReceived,
        reviewsWrittenCount: u.reviewsWrittenCount,
        sellerReviewsReceivedCount: u.sellerReviewsReceivedCount,
        activityScore,
        reviewerScore,
        sellerScore,
      };
    });

    const activeUsers = all
      .filter(u => u.activityScore > 0)
      .sort((a, b) => b.activityScore - a.activityScore || b.commentsCount - a.commentsCount)
      .slice(0, 20);

    const mostActive = activeUsers.length > 0
      ? activeUsers
      : [...all]
          .sort((a, b) =>
            b.completedExchanges - a.completedExchanges ||
            b.rating - a.rating ||
            a.name.localeCompare(b.name, 'pl')
          )
          .slice(0, 20);

    const topReviewers = all
      .filter(u => u.reviewerScore > 0)
      .sort((a, b) => b.reviewerScore - a.reviewerScore || b.reviewsWrittenCount - a.reviewsWrittenCount)
      .slice(0, 20);

    const topSellers = all
      .filter(u => u.listingsCount > 0 || u.completedExchanges > 0 || u.sellerReviewsReceivedCount > 0)
      .sort((a, b) => b.sellerScore - a.sellerScore || b.rating - a.rating)
      .slice(0, 20);

    return res.json({
      mostActive,
      topReviewers,
      topSellers,
      totalUsers: all.length,
    });
  } catch (err) {
    console.error('Error computing reader rankings:', err.message);
    return res.status(500).json({ error: 'Nie udało się obliczyć rankingów czytelników.' });
  }
});

// ── Stripe Connect Seller Onboarding Endpoints ────────────────────────────────

// POST /api/payments/connect/onboard
app.post('/api/payments/connect/onboard', requireAuth(), writeApiRateLimiter, async (req, res) => {
  if (!stripe) {
    return res.status(503).json({
      error: 'Stripe Connect nie jest jeszcze skonfigurowany (brak STRIPE_SECRET_KEY na serwerze).',
      configured: false,
    });
  }
  const userId = String(req.body?.userId || '').trim();
  const email = String(req.body?.email || '').trim().toLowerCase();
  if (!userId || !email) {
    return res.status(400).json({ error: 'Wymagane userId i email.' });
  }

  try {
    let accountId = null;
    if (pool) {
      const { rows } = await pool.query(
        'SELECT stripe_account_id FROM users WHERE id = $1 OR LOWER(email) = $2 LIMIT 1',
        [userId, email]
      );
      if (rows.length > 0) accountId = rows[0].stripe_account_id;
    } else if (inMemoryUsers[email]) {
      accountId = inMemoryUsers[email].stripeAccountId || null;
    }

    if (!accountId) {
      const account = await stripe.accounts.create({
        type: 'express',
        country: 'PL',
        email,
        capabilities: {
          card_payments: { requested: true },
          transfers: { requested: true },
        },
        business_type: 'individual',
        metadata: { userId, email },
      });
      accountId = account.id;

      if (pool) {
        await pool.query(
          `UPDATE users SET
             stripe_account_id = $1::text,
             raw_json = jsonb_set(COALESCE(raw_json, '{}'::jsonb), '{stripeAccountId}', to_jsonb($1::text)),
             updated_at = NOW()
           WHERE id = $2 OR LOWER(email) = $3`,
          [accountId, userId, email]
        );
      } else if (inMemoryUsers[email]) {
        inMemoryUsers[email].stripeAccountId = accountId;
      }
    }

    const isAndroid = String(req.body?.platform || '').toLowerCase() === 'android';
    const returnUrls = buildStripeReturnUrls(req, isAndroid, {
      success: { connect: 'success' },
      cancel: { connect: 'refresh' },
    });

    const accountLink = await stripe.accountLinks.create({
      account: accountId,
      refresh_url: returnUrls.cancelUrl,
      return_url: returnUrls.successUrl,
      type: 'account_onboarding',
    });

    return res.json({
      success: true,
      configured: true,
      accountId,
      url: accountLink.url,
    });
  } catch (err) {
    console.error('Stripe Connect onboard error:', err.message);
    return res.status(500).json({ error: `Błąd Stripe Connect: ${err.message}` });
  }
});

// GET /api/payments/connect/status?userId=...&email=...
app.get('/api/payments/connect/status', requireAuth(), async (req, res) => {
  const userId = String(req.query.userId || '').trim();
  const email = String(req.query.email || '').trim().toLowerCase();
  if (!stripe) {
    return res.json({
      configured: false,
      connected: false,
      onboardingCompleted: false,
      payoutsEnabled: false,
    });
  }
  if (!userId && !email) {
    return res.status(400).json({ error: 'Wymagane userId lub email.' });
  }

  try {
    let accountId = null;
    if (pool) {
      const { rows } = await pool.query(
        'SELECT stripe_account_id FROM users WHERE ($1 <> \'\' AND id = $1) OR ($2 <> \'\' AND LOWER(email) = $2) LIMIT 1',
        [userId, email]
      );
      if (rows.length > 0) accountId = rows[0].stripe_account_id;
    } else if (email && inMemoryUsers[email]) {
      accountId = inMemoryUsers[email].stripeAccountId || null;
    }

    if (!accountId) {
      return res.json({
        configured: true,
        connected: false,
        onboardingCompleted: false,
        payoutsEnabled: false,
      });
    }

    const account = await stripe.accounts.retrieve(accountId);
    const completed = Boolean(account.charges_enabled && account.payouts_enabled);
    if (pool) {
      await pool.query(
        `UPDATE users SET
           stripe_onboarding_completed = $1,
           raw_json = jsonb_set(
             jsonb_set(COALESCE(raw_json, '{}'::jsonb), '{stripeOnboardingCompleted}', to_jsonb($1::boolean)),
             '{payoutIdentityVerified}', to_jsonb($1::boolean)
           ),
           updated_at = NOW()
         WHERE stripe_account_id = $2`,
        [completed, accountId]
      );
    }

    return res.json({
      configured: true,
      connected: true,
      accountId,
      onboardingCompleted: completed,
      payoutsEnabled: Boolean(account.payouts_enabled),
      detailsSubmitted: Boolean(account.details_submitted),
    });
  } catch (err) {
    console.error('Stripe Connect status error:', err.message);
    return res.status(500).json({ error: `Błąd sprawdzania statusu Stripe: ${err.message}` });
  }
});

// ── Chat & Messages API Endpoints ──────────────────────────────────────────────
const chatSseClients = new Map(); // userId -> Set<res>

function sendChatSseEvent(userIds, eventName, payload) {
  if (!Array.isArray(userIds) || userIds.length === 0) return;
  const serialized = `event: ${eventName}\ndata: ${JSON.stringify(payload)}\n\n`;
  const uniqueIds = new Set(userIds.filter(Boolean));
  for (const uid of uniqueIds) {
    const clients = chatSseClients.get(String(uid));
    if (!clients || clients.size === 0) continue;
    for (const clientRes of clients) {
      try {
        clientRes.write(serialized);
      } catch (_) {
        clients.delete(clientRes);
      }
    }
  }
}

// GET /api/conversations/stream?userId=... (Server-Sent Events for real-time chat)
app.get('/api/conversations/stream', requireAuth({ allowQueryToken: true }), (req, res) => {
  const userId = String(req.query.userId || '').trim();
  if (!userId) {
    return res.status(400).json({ error: 'Missing userId query parameter' });
  }

  res.setHeader('Content-Type', 'text/event-stream; charset=utf-8');
  res.setHeader('Cache-Control', 'no-cache, no-transform');
  res.setHeader('Connection', 'keep-alive');
  res.setHeader('X-Accel-Buffering', 'no');
  if (typeof res.flushHeaders === 'function') {
    res.flushHeaders();
  }

  if (!chatSseClients.has(userId)) {
    chatSseClients.set(userId, new Set());
  }
  chatSseClients.get(userId).add(res);

  res.write(`event: connected\ndata: ${JSON.stringify({ userId })}\n\n`);

  const heartbeat = setInterval(() => {
    try {
      res.write(': ping\n\n');
    } catch (_) {
      clearInterval(heartbeat);
    }
  }, 25000);

  req.on('close', () => {
    clearInterval(heartbeat);
    const clients = chatSseClients.get(userId);
    if (clients) {
      clients.delete(res);
      if (clients.size === 0) {
        chatSseClients.delete(userId);
      }
    }
  });
});

function formatConversationForUser(conv, messages, userId, avatarByUserId = {}) {
  const isBuyer = conv.buyer_id === userId;
  const otherUserId = isBuyer ? conv.seller_id : conv.buyer_id;
  const otherUserAvatarUrl =
    (isBuyer ? conv.seller_avatar_url : conv.buyer_avatar_url) ||
    avatarByUserId[otherUserId] ||
    null;
  return {
    id: conv.id,
    listingId: conv.listing_id,
    bookTitle: conv.book_title,
    bookAuthor: conv.book_author,
    bookCoverUrl: conv.book_cover_url || null,
    otherUserId,
    otherUserName: (isBuyer ? conv.seller_name : conv.buyer_name) || 'Czytelnik',
    otherUserCity: (isBuyer ? conv.seller_city : conv.buyer_city) || 'Warszawa',
    otherUserAvatarUrl,
    updatedAt: conv.updated_at,
    unreadCount: 0,
    messages: (messages || []).map(m => ({
      id: m.id,
      senderId: m.sender_id,
      senderName: m.sender_name || 'Czytelnik',
      text: m.text || '',
      timestamp: m.created_at,
      isMe: m.sender_id === userId,
      isRead: Boolean(m.read_at),
      isDelivered: true,
      proposal: m.proposal_data || null,
    })),
  };
}

// GET /api/conversations?userId=...
app.get('/api/conversations', requireAuth(), async (req, res) => {
  const userId = String(req.query.userId || '').trim();
  if (!userId) {
    return res.status(400).json({ error: 'Missing userId query parameter' });
  }

  if (pool) {
    try {
      const convRes = await pool.query(
        `SELECT c.*,
                bu.avatar_url AS buyer_avatar_url,
                su.avatar_url AS seller_avatar_url
         FROM conversations c
         LEFT JOIN users bu ON bu.id = c.buyer_id
         LEFT JOIN users su ON su.id = c.seller_id
         WHERE c.buyer_id = $1 OR c.seller_id = $1
         ORDER BY c.updated_at DESC`,
        [userId]
      );
      if (convRes.rows.length === 0) {
        return res.json([]);
      }

      const convIds = convRes.rows.map(c => c.id);
      const msgRes = await pool.query(
        `SELECT * FROM messages
         WHERE conversation_id = ANY($1::varchar[])
         ORDER BY created_at ASC`,
        [convIds]
      );

      const msgsByConv = {};
      for (const m of msgRes.rows) {
        if (!msgsByConv[m.conversation_id]) msgsByConv[m.conversation_id] = [];
        msgsByConv[m.conversation_id].push(m);
      }

      const formatted = convRes.rows.map(c =>
        formatConversationForUser(c, msgsByConv[c.id] || [], userId)
      );
      return res.json(formatted);
    } catch (err) {
      console.error('Error fetching conversations:', err.message);
      return res.status(500).json({ error: 'Failed to fetch conversations' });
    }
  }

  const avatarByUserId = {};
  for (const u of Object.values(inMemoryUsers)) {
    if (u && u.id && u.avatarUrl) {
      avatarByUserId[u.id] = u.avatarUrl;
    }
  }
  const userConvs = inMemoryConversations
    .filter(c => c.buyer_id === userId || c.seller_id === userId)
    .sort((a, b) => new Date(b.updated_at) - new Date(a.updated_at));
  return res.json(
    userConvs.map(c =>
      formatConversationForUser(
        c,
        inMemoryMessages.filter(m => m.conversation_id === c.id),
        userId,
        avatarByUserId
      )
    )
  );
});

// POST /api/conversations
app.post('/api/conversations', requireAuth(), writeApiRateLimiter, async (req, res) => {
  const body = req.body || {};
  const {
    id,
    listingId,
    bookTitle,
    bookAuthor,
    bookCoverUrl,
    buyerId,
    buyerName,
    buyerCity,
    sellerId,
    sellerName,
    sellerCity,
  } = body;

  if (!listingId || !buyerId || !sellerId) {
    return res.status(400).json({ error: 'Missing listingId, buyerId, or sellerId' });
  }

  const convModResult = moderatePayload(
    {
      bookTitle,
      bookAuthor,
      buyerName,
      sellerName,
    },
    { bookCoverUrl }
  );
  if (!convModResult.ok) {
    return res.status(400).json({
      error: convModResult.reason,
      code: 'CONTENT_MODERATION_BLOCKED',
      category: convModResult.category,
      field: convModResult.field,
    });
  }

  const convId = id || `conv_${listingId}_${buyerId}`;

  if (pool) {
    try {
      const existing = await pool.query(
        `SELECT c.*,
                bu.avatar_url AS buyer_avatar_url,
                su.avatar_url AS seller_avatar_url
         FROM conversations c
         LEFT JOIN users bu ON bu.id = c.buyer_id
         LEFT JOIN users su ON su.id = c.seller_id
         WHERE c.id = $1 OR (c.listing_id = $2 AND c.buyer_id = $3 AND c.seller_id = $4)
         LIMIT 1`,
        [convId, listingId, buyerId, sellerId]
      );
      if (existing.rows.length > 0) {
        const conv = existing.rows[0];
        const msgs = await pool.query(
          'SELECT * FROM messages WHERE conversation_id = $1 ORDER BY created_at ASC',
          [conv.id]
        );
        return res.json(formatConversationForUser(conv, msgs.rows, buyerId));
      }

      const insertRes = await pool.query(
        `INSERT INTO conversations (
          id, listing_id, book_title, book_author, book_cover_url,
          buyer_id, buyer_name, buyer_city, seller_id, seller_name, seller_city,
          updated_at, created_at
        ) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, NOW(), NOW())
        RETURNING *`,
        [
          convId,
          listingId,
          bookTitle || 'Książka',
          bookAuthor || 'Autor nieznany',
          bookCoverUrl || null,
          buyerId,
          buyerName || 'Czytelnik',
          buyerCity || 'Warszawa',
          sellerId,
          sellerName || 'Czytelnik',
          sellerCity || 'Warszawa',
        ]
      );
      const createdConv = insertRes.rows[0];
      const usersRes = await pool.query(
        'SELECT id, avatar_url FROM users WHERE id = ANY($1::varchar[])',
        [[buyerId, sellerId]]
      );
      const avatarByUserId = {};
      for (const u of usersRes.rows) {
        if (u.avatar_url) avatarByUserId[u.id] = u.avatar_url;
      }
      return res.status(201).json(formatConversationForUser(createdConv, [], buyerId, avatarByUserId));
    } catch (err) {
      console.error('Error creating conversation:', err.message);
      return res.status(500).json({ error: 'Failed to create conversation' });
    }
  }

  let conv = inMemoryConversations.find(
    c => c.id === convId || (c.listing_id === listingId && c.buyer_id === buyerId && c.seller_id === sellerId)
  );
  if (!conv) {
    conv = {
      id: convId,
      listing_id: listingId,
      book_title: bookTitle || 'Książka',
      book_author: bookAuthor || 'Autor nieznany',
      book_cover_url: bookCoverUrl || null,
      buyer_id: buyerId,
      buyer_name: buyerName || 'Czytelnik',
      buyer_city: buyerCity || 'Warszawa',
      seller_id: sellerId,
      seller_name: sellerName || 'Czytelnik',
      seller_city: sellerCity || 'Warszawa',
      updated_at: new Date().toISOString(),
    };
    inMemoryConversations.unshift(conv);
  }
  const msgs = inMemoryMessages.filter(m => m.conversation_id === conv.id);
  const avatarByUserId = {};
  for (const u of Object.values(inMemoryUsers)) {
    if (u && u.id && u.avatarUrl) {
      avatarByUserId[u.id] = u.avatarUrl;
    }
  }
  return res.status(201).json(formatConversationForUser(conv, msgs, buyerId, avatarByUserId));
});

// POST /api/conversations/:id/messages
app.post('/api/conversations/:id/messages', requireAuth(), writeApiRateLimiter, async (req, res) => {
  const convId = req.params.id;
  const { id, senderId, senderName, text, proposal, timestamp } = req.body || {};

  if (!senderId) {
    return res.status(400).json({ error: 'Missing senderId' });
  }

  const msgModResult = moderatePayload(
    {
      text,
      senderName,
      offeredBookTitle: proposal && proposal.offeredBookTitle,
      offeredBookAuthor: proposal && proposal.offeredBookAuthor,
    },
    {
      offeredBookCover: proposal && proposal.offeredBookCover,
    }
  );
  if (!msgModResult.ok) {
    return res.status(400).json({
      error: msgModResult.reason,
      code: 'CONTENT_MODERATION_BLOCKED',
      category: msgModResult.category,
      field: msgModResult.field,
    });
  }

  const msgId = id || `msg_${Date.now()}`;
  const createdAt = timestamp || new Date().toISOString();

  if (pool) {
    try {
      await pool.query(
        `INSERT INTO messages (
          id, conversation_id, sender_id, sender_name, text, is_me, proposal_data, created_at
        ) VALUES ($1, $2, $3, $4, $5, false, $6, $7)
        ON CONFLICT (id) DO NOTHING`,
        [
          msgId,
          convId,
          senderId,
          senderName || 'Czytelnik',
          text || '',
          proposal ? JSON.stringify(proposal) : null,
          createdAt,
        ]
      );
      await pool.query(
        'UPDATE conversations SET updated_at = NOW() WHERE id = $1',
        [convId]
      );

      // Dispatch push notification & SSE event to conversation participants
      let participantIds = [senderId];
      try {
        const convRes = await pool.query(
          'SELECT buyer_id, seller_id, book_title FROM conversations WHERE id = $1 LIMIT 1',
          [convId]
        );
        if (convRes.rows.length > 0) {
          const convRow = convRes.rows[0];
          participantIds = [convRow.buyer_id, convRow.seller_id];
          const recipientId = convRow.buyer_id === senderId ? convRow.seller_id : convRow.buyer_id;
          if (recipientId && recipientId !== senderId) {
            const userRes = await pool.query(
              'SELECT email FROM users WHERE id = $1 LIMIT 1',
              [recipientId]
            );
            const recipientEmail = userRes.rows[0]?.email;
            if (recipientEmail) {
              const preview = String(text || '').trim() || 'Nowa propozycja wymiany';
              dispatchPushNotification({
                targetEmail: recipientEmail,
                title: `${senderName || 'Czytelnik'} (${convRow.book_title || 'Wiadomość'})`,
                message: preview,
                type: 'chat',
                data: {
                  conversationId: convId,
                  notificationId: msgId,
                  senderName: senderName || 'Czytelnik',
                  bookTitle: convRow.book_title || '',
                  url: `/?chat=${encodeURIComponent(convId)}`,
                },
              });
            }
          }
        }
      } catch (pushErr) {
        console.error('Chat push lookup error:', pushErr.message);
      }

      const responseMsg = {
        id: msgId,
        senderId,
        senderName: senderName || 'Czytelnik',
        text: text || '',
        timestamp: createdAt,
        isRead: false,
        isDelivered: true,
        proposal: proposal || null,
      };
      sendChatSseEvent(participantIds, 'new_message', {
        conversationId: convId,
        message: responseMsg,
      });

      return res.status(201).json(responseMsg);
    } catch (err) {
      console.error('Error sending message:', err.message);
      return res.status(500).json({ error: 'Failed to send message' });
    }
  }

  const msg = {
    id: msgId,
    conversation_id: convId,
    sender_id: senderId,
    sender_name: senderName || 'Czytelnik',
    text: text || '',
    proposal_data: proposal || null,
    created_at: createdAt,
  };
  inMemoryMessages.push(msg);
  const conv = inMemoryConversations.find(c => c.id === convId);
  if (conv) conv.updated_at = createdAt;
  const responseMsg = {
    id: msgId,
    senderId,
    senderName: msg.sender_name,
    text: msg.text,
    timestamp: createdAt,
    isRead: false,
    isDelivered: true,
    proposal: proposal || null,
  };
  if (conv) {
    sendChatSseEvent([conv.buyer_id, conv.seller_id], 'new_message', {
      conversationId: convId,
      message: responseMsg,
    });
  }
  return res.status(201).json(responseMsg);
});

// POST /api/conversations/:id/read
app.post('/api/conversations/:id/read', requireAuth(), async (req, res) => {
  const convId = req.params.id;
  const userId = String((req.body && req.body.userId) || '').trim();
  if (!userId) {
    return res.status(400).json({ error: 'Missing userId' });
  }

  const readAt = new Date().toISOString();
  if (pool) {
    try {
      const updateRes = await pool.query(
        `UPDATE messages
         SET read_at = NOW()
         WHERE conversation_id = $1
           AND sender_id <> $2
           AND read_at IS NULL
         RETURNING id`,
        [convId, userId]
      );
      if (updateRes.rows.length > 0) {
        const convRes = await pool.query(
          'SELECT buyer_id, seller_id FROM conversations WHERE id = $1 LIMIT 1',
          [convId]
        );
        if (convRes.rows.length > 0) {
          sendChatSseEvent(
            [convRes.rows[0].buyer_id, convRes.rows[0].seller_id],
            'messages_read',
            { conversationId: convId, readerId: userId, readAt }
          );
        }
      }
      return res.json({
        success: true,
        updatedCount: updateRes.rows.length,
        readAt,
      });
    } catch (err) {
      console.error('Error marking conversation read:', err.message);
      return res.status(500).json({ error: 'Failed to mark conversation read' });
    }
  }

  let updatedCount = 0;
  for (const m of inMemoryMessages) {
    if (m.conversation_id === convId && m.sender_id !== userId && !m.read_at) {
      m.read_at = readAt;
      updatedCount++;
    }
  }
  if (updatedCount > 0) {
    const conv = inMemoryConversations.find(c => c.id === convId);
    if (conv) {
      sendChatSseEvent([conv.buyer_id, conv.seller_id], 'messages_read', {
        conversationId: convId,
        readerId: userId,
        readAt,
      });
    }
  }
  return res.json({ success: true, updatedCount, readAt });
});

// PATCH /api/conversations/:id/proposals/:proposalId
app.patch('/api/conversations/:id/proposals/:proposalId', requireAuth(), writeApiRateLimiter, async (req, res) => {
  const { id: convId, proposalId } = req.params;
  const { status } = req.body || {};
  if (!['pending', 'accepted', 'declined'].includes(status)) {
    return res.status(400).json({ error: 'Invalid proposal status' });
  }

  if (pool) {
    try {
      await pool.query(
        `UPDATE messages
         SET proposal_data = jsonb_set(proposal_data, '{status}', to_jsonb($1::text))
         WHERE conversation_id = $2
           AND proposal_data IS NOT NULL
           AND proposal_data->>'id' = $3`,
        [status, convId, proposalId]
      );
      const convRes = await pool.query(
        'SELECT buyer_id, seller_id FROM conversations WHERE id = $1 LIMIT 1',
        [convId]
      );
      if (convRes.rows.length > 0) {
        sendChatSseEvent(
          [convRes.rows[0].buyer_id, convRes.rows[0].seller_id],
          'proposal_updated',
          { conversationId: convId, proposalId, status }
        );
      }
      return res.json({ success: true, proposalId, status });
    } catch (err) {
      console.error('Error updating proposal status:', err.message);
      return res.status(500).json({ error: 'Failed to update proposal status' });
    }
  }

  for (const m of inMemoryMessages) {
    if (m.conversation_id === convId && m.proposal_data && m.proposal_data.id === proposalId) {
      m.proposal_data.status = status;
    }
  }
  const conv = inMemoryConversations.find(c => c.id === convId);
  if (conv) {
    sendChatSseEvent([conv.buyer_id, conv.seller_id], 'proposal_updated', {
      conversationId: convId,
      proposalId,
      status,
    });
  }
  return res.json({ success: true, proposalId, status });
});

// DELETE /api/conversations/:id
app.delete('/api/conversations/:id', requireAuth(), writeApiRateLimiter, async (req, res) => {
  const convId = req.params.id;
  if (pool) {
    try {
      await pool.query('DELETE FROM messages WHERE conversation_id = $1', [convId]);
      await pool.query('DELETE FROM conversations WHERE id = $1', [convId]);
      return res.json({ success: true, id: convId });
    } catch (err) {
      console.error('Error deleting conversation:', err.message);
      return res.status(500).json({ error: 'Failed to delete conversation' });
    }
  }
  inMemoryMessages = inMemoryMessages.filter(m => m.conversation_id !== convId);
  inMemoryConversations = inMemoryConversations.filter(c => c.id !== convId);
  return res.json({ success: true, id: convId });
});

// ── Dynamic Open Graph & Static Flutter Web Serving ────────────────────────────
const publicPath = path.join(__dirname, 'public');

function getIndexHtmlTemplate() {
  const possiblePaths = [
    path.join(publicPath, 'index.html'),
    path.join(__dirname, '..', 'build', 'web', 'index.html'),
    path.join(__dirname, '..', 'web', 'index.html')
  ];
  for (const p of possiblePaths) {
    if (fs.existsSync(p)) {
      try {
        return fs.readFileSync(p, 'utf8');
      } catch (e) {
        console.error('Error reading index.html from ' + p, e.message);
      }
    }
  }
  return null;
}

function injectOpenGraphTags(html, { title, description, imageUrl, pageUrl }) {
  const escapeHtml = (str) => String(str || '')
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;');

  const safeTitle = escapeHtml(title);
  const safeDesc = escapeHtml(description);
  const safeImage = escapeHtml(imageUrl);
  const safeUrl = escapeHtml(pageUrl);

  let updated = html;

  // Replace <title>
  updated = updated.replace(/<title>.*?<\/title>/i, `<title>${safeTitle}</title>`);

  // Replace <meta name="title">
  if (/<meta\s+name=["']title["']/i.test(updated)) {
    updated = updated.replace(/<meta\s+name=["']title["']\s+content=["'][^"']*["']\s*\/?>/i,
      `<meta name="title" content="${safeTitle}">`);
  }

  // Replace <meta name="description">
  if (/<meta\s+name=["']description["']/i.test(updated)) {
    updated = updated.replace(/<meta\s+name=["']description["']\s+content=["'][^"']*["']\s*\/?>/i,
      `<meta name="description" content="${safeDesc}">`);
  }

  // Replace og:title
  if (/<meta\s+property=["']og:title["']/i.test(updated)) {
    updated = updated.replace(/<meta\s+property=["']og:title["']\s+content=["'][^"']*["']\s*\/?>/i,
      `<meta property="og:title" content="${safeTitle}">`);
  }

  // Replace og:description
  if (/<meta\s+property=["']og:description["']/i.test(updated)) {
    updated = updated.replace(/<meta\s+property=["']og:description["']\s+content=["'][^"']*["']\s*\/?>/i,
      `<meta property="og:description" content="${safeDesc}">`);
  }

  // Replace og:url
  if (/<meta\s+property=["']og:url["']/i.test(updated)) {
    updated = updated.replace(/<meta\s+property=["']og:url["']\s+content=["'][^"']*["']\s*\/?>/i,
      `<meta property="og:url" content="${safeUrl}">`);
  }

  // Replace canonical link
  if (/<link\s+rel=["']canonical["']/i.test(updated)) {
    updated = updated.replace(/<link\s+rel=["']canonical["']\s+href=["'][^"']*["']\s*\/?>/i,
      `<link rel="canonical" href="${safeUrl}">`);
  }

  // Replace og:image
  if (/<meta\s+property=["']og:image["']/i.test(updated)) {
    updated = updated.replace(/<meta\s+property=["']og:image["']\s+content=["'][^"']*["']\s*\/?>/i,
      `<meta property="og:image" content="${safeImage}">`);
  }

  // Replace og:image:secure_url
  if (/<meta\s+property=["']og:image:secure_url["']/i.test(updated)) {
    updated = updated.replace(/<meta\s+property=["']og:image:secure_url["']\s+content=["'][^"']*["']\s*\/?>/i,
      `<meta property="og:image:secure_url" content="${safeImage}">`);
  }

  // Update og:image:type to match JPEG when serving generated OG cover card
  if (/<meta\s+property=["']og:image:type["']/i.test(updated)) {
    const imgType = imageUrl.includes('/og-image') ? 'image/jpeg' : 'image/png';
    updated = updated.replace(/<meta\s+property=["']og:image:type["']\s+content=["'][^"']*["']\s*\/?>/i,
      `<meta property="og:image:type" content="${imgType}">`);
  }

  // Replace twitter:title
  if (/<meta\s+name=["']twitter:title["']/i.test(updated)) {
    updated = updated.replace(/<meta\s+name=["']twitter:title["']\s+content=["'][^"']*["']\s*\/?>/i,
      `<meta name="twitter:title" content="${safeTitle}">`);
  }

  // Replace twitter:description
  if (/<meta\s+name=["']twitter:description["']/i.test(updated)) {
    updated = updated.replace(/<meta\s+name=["']twitter:description["']\s+content=["'][^"']*["']\s*\/?>/i,
      `<meta name="twitter:description" content="${safeDesc}">`);
  }

  // Replace twitter:image
  if (/<meta\s+name=["']twitter:image["']/i.test(updated)) {
    updated = updated.replace(/<meta\s+name=["']twitter:image["']\s+content=["'][^"']*["']\s*\/?>/i,
      `<meta name="twitter:image" content="${safeImage}">`);
  }

  // Replace twitter:url
  if (/<meta\s+name=["']twitter:url["']/i.test(updated)) {
    updated = updated.replace(/<meta\s+name=["']twitter:url["']\s+content=["'][^"']*["']\s*\/?>/i,
      `<meta name="twitter:url" content="${safeUrl}">`);
  }

  return updated;
}

app.use('/api/ai', createChatbotRouter({
  pool,
  getInMemoryListings: () => inMemoryListings,
  extractClientIp,
}));

// GET /sitemap.xml (dynamic XML sitemap with active listings for SEO)
app.get('/sitemap.xml', async (req, res) => {
  try {
    const baseUrl = resolveBaseUrl(req, 'https://czytella.pl');
    let listings = [];
    if (pool) {
      const { rows } = await pool.query(
        `SELECT id, raw_json, created_at
         FROM listings
         WHERE COALESCE(is_sold, false) = false
         ORDER BY created_at DESC
         LIMIT 45000`
      );
      listings = rows
        .map((r) => {
          const raw = r.raw_json || {};
          return {
            ...raw,
            id: raw.id || r.id,
            createdAt: raw.createdAt || r.created_at,
          };
        })
        .filter((l) => l && l.id);
    } else {
      listings = inMemoryListings.filter((l) => l && !l.isSold);
    }

    const xml = buildSitemapXml(listings, { baseUrl });
    res.setHeader('Content-Type', 'application/xml; charset=utf-8');
    res.setHeader('Cache-Control', 'public, max-age=1800');
    return res.send(xml);
  } catch (err) {
    console.error('Error generating dynamic sitemap.xml:', err.message);
    return res.status(500).type('text/plain').send('Failed to generate sitemap');
  }
});

// Serve static compiled assets (.js, .wasm, icons, css, etc.)
// index: false ensures root '/' and SPA URLs reach our dynamic handler below
app.use(express.static(publicPath, {
  index: false,
  maxAge: '1d',
  setHeaders: (res, filePath) => {
    if (filePath.endsWith('.html')) {
      res.setHeader('Cache-Control', 'no-cache');
    }
  }
}));

app.get('*', async (req, res) => {
  // If requesting a static resource with an extension that wasn't found in publicPath, return 404
  const ext = path.extname(req.path);
  if (ext && ext !== '.html') {
    return res.status(404).send('Not found');
  }

  const rawHtml = getIndexHtmlTemplate();
  if (!rawHtml) {
    return res.status(200).send('Czytella API Backend is running. Deploy frontend assets to public/ to view web app.');
  }

  // Check if a listing was requested
  // Supports ?listing=ID, ?id=ID, /ogloszenie/ID, /listing/ID, /ksiazka/ID
  let listingId = req.query.listing || req.query.id;
  if (!listingId) {
    const pathMatch = req.path.match(/^\/(?:ogloszenie|listing|ksiazka)\/([^/?#]+)/i);
    if (pathMatch) {
      listingId = decodeURIComponent(pathMatch[1]);
    }
  }

  if (listingId) {
    const listing = await findListingById(listingId);
    if (listing) {
      const baseUrl = resolveBaseUrl(req, 'https://czytella.pl');
      const pageUrl = buildListingCanonicalUrl(listing.id, baseUrl);

      let effectiveCoverUrl = listing.coverUrl ? listing.coverUrl.trim() : '';
      if (effectiveCoverUrl.startsWith('data:image/') || effectiveCoverUrl.startsWith('http') || effectiveCoverUrl.startsWith('//')) {
        effectiveCoverUrl = `${baseUrl}/api/listings/${encodeURIComponent(listing.id)}/og-image`;
      } else {
        effectiveCoverUrl = `${baseUrl}/icons/og-image.png`;
      }

      const conditionLabels = {
        asNew: 'Jak nowa',
        veryGood: 'Bardzo dobry',
        good: 'Dobry',
        acceptable: 'Ślady używania'
      };
      const conditionText = conditionLabels[listing.condition] || listing.condition || 'Dobry';

      let typeText = 'Wymiana lub sprzedaż';
      if (listing.type === 'exchange') {
        typeText = 'Tylko wymiana';
      } else if (listing.type === 'sale') {
        typeText = `Sprzedaż: ${listing.price ? listing.price + ' zł' : ''}`;
      } else if (listing.price) {
        typeText = `Wymiana lub sprzedaż (${listing.price} zł)`;
      }

      const locParts = [listing.city, listing.district].filter(Boolean);
      const locText = locParts.length > 0 ? locParts.join(', ') : 'Polska';

      const title = `📚 ${listing.title} – ${listing.author} | Czytella`;
      const description = `${typeText} • Lokalizacja: ${locText} • Stan: ${conditionText}. Kliknij, aby przejść do ogłoszenia w aplikacji Czytella!`;

      const ogHtml = injectOpenGraphTags(rawHtml, {
        title,
        description,
        imageUrl: effectiveCoverUrl,
        pageUrl
      });

      const jsonLd = buildListingJsonLd(listing, {
        baseUrl,
        pageUrl,
        imageUrl: effectiveCoverUrl,
      });

      const injectedHtml = injectSeoIntoHtml(ogHtml, {
        canonicalUrl: pageUrl,
        jsonLd,
      });

      res.setHeader('Content-Type', 'text/html; charset=utf-8');
      res.setHeader('Cache-Control', 'no-cache, no-store, must-revalidate');
      return res.send(injectedHtml);
    }
  }

  // Normal request without listing: serve index.html
  res.setHeader('Content-Type', 'text/html; charset=utf-8');
  res.setHeader('Cache-Control', 'no-cache');
  return res.send(rawHtml);
});

app.listen(port, () => {
  console.log(`🚀 Czytella server listening on port ${port}`);
});
