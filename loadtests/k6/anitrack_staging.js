/**
 * AniTrack Staging Load, Spike & Soak Suite (k6)
 *
 * Target: Isolated staging cluster running PostgreSQL + Redis + uvicorn --workers 4.
 * SAFETY: Never run against production URLs without explicit authorization.
 *
 * Usage examples:
 *   k6 run -e STAGING_BASE_URL=https://staging.anitrack.local -e K6_PROFILE=steady loadtests/k6/anitrack_staging.js
 *   k6 run -e STAGING_BASE_URL=https://staging.anitrack.local -e K6_PROFILE=spike -e STAGING_USER=load@example.com -e STAGING_PASS=Secret123! loadtests/k6/anitrack_staging.js
 */

import http from 'k6/http';
import ws from 'k6/ws';
import { check, fail, sleep } from 'k6';
import { Rate, Trend } from 'k6/metrics';

const BASE = (__ENV.STAGING_BASE_URL || '').replace(/\/+$/, '');
if (!BASE) {
  throw new Error('STAGING_BASE_URL env var is required (e.g. http://127.0.0.1:8000).');
}
if (/^https?:\/\/(anitrack\.|www\.|api\.)?production/i.test(BASE) && __ENV.ALLOW_PROD !== 'YES') {
  throw new Error(`Refusing to execute load test against production-like host: ${BASE}`);
}

const PROFILE = (__ENV.K6_PROFILE || 'steady').toLowerCase();
const TEST_USER = __ENV.STAGING_USER || '';
const TEST_PASS = __ENV.STAGING_PASS || '';
const ADMIN_TOKEN = __ENV.STAGING_ADMIN_TOKEN || '';
const ANIME_ID = Number(__ENV.STAGING_ANIME_ID || '1');
const WATCH_ROOM_ID = __ENV.STAGING_WATCH_ROOM_ID || '';

const readDuration = new Trend('anitrack_read_duration', true);
const writeDuration = new Trend('anitrack_write_duration', true);
const wsConnectSuccess = new Rate('anitrack_ws_success');

function buildScenarios() {
  if (PROFILE === 'spike') {
    return {
      release_day_spike: {
        executor: 'ramping-vus',
        stages: [
          { duration: '1m', target: 50 },
          { duration: '2m', target: 250 },
          { duration: '1m', target: 50 },
          { duration: '1m', target: 0 },
        ],
      },
    };
  }
  if (PROFILE === 'mutation_burst') {
    return {
      viral_mutation_burst: {
        executor: 'constant-vus',
        vus: 100,
        duration: '3m',
        exec: 'mutationBurstFlow',
      },
    };
  }
  if (PROFILE === 'soak') {
    return {
      one_hour_soak: {
        executor: 'constant-vus',
        vus: 80,
        duration: '60m',
      },
    };
  }
  return {
    baseline_steady: {
      executor: 'ramping-vus',
      stages: [
        { duration: '1m', target: 25 },
        { duration: '3m', target: 50 },
        { duration: '1m', target: 0 },
      ],
    },
  };
}

export const options = {
  scenarios: buildScenarios(),
  thresholds: {
    http_req_failed: ['rate<0.005'],
    http_req_duration: ['p(95)<400', 'p(99)<1200'],
    'anitrack_read_duration': ['p(95)<400'],
    'anitrack_write_duration': ['p(95)<700'],
  },
  summaryTrendStats: ['avg', 'min', 'med', 'p(90)', 'p(95)', 'p(99)', 'max'],
};

export function setup() {
  let userToken = '';
  if (TEST_USER && TEST_PASS) {
    const loginRes = http.post(
      `${BASE}/api/v1/auth/login`,
      JSON.stringify({ email: TEST_USER, password: TEST_PASS }),
      { headers: { 'Content-Type': 'application/json' }, tags: { kind: 'write', route: 'auth_login' } }
    );
    if (loginRes.status === 200) {
      userToken = loginRes.json('access_token') || '';
    }
  }
  return { userToken };
}

function getHeaders(token) {
  const h = { Accept: 'application/json' };
  if (token) {
    h.Authorization = `Bearer ${token}`;
  }
  return h;
}

function recordGet(url, routeTag, headers) {
  const res = http.get(url, { headers, tags: { kind: 'read', route: routeTag } });
  readDuration.add(res.timings.duration);
  return res;
}

export default function (data) {
  const headers = getHeaders(data.userToken);
  const roll = Math.random() * 100;

  if (roll < 30) {
    // 30%: Discovery & Anime Detail
    const rBundle = recordGet(`${BASE}/api/v1/anime/discover-bundle`, 'discover_bundle', headers);
    check(rBundle, { 'discover-bundle 200': (r) => r.status === 200 });

    const rDetail = recordGet(`${BASE}/api/v1/anime/${ANIME_ID}`, 'anime_detail', headers);
    check(rDetail, { 'anime detail 200/404': (r) => r.status === 200 || r.status === 404 });

    const rNew = recordGet(`${BASE}/api/v1/anime/new-episodes?page=1&per_page=20`, 'new_episodes', headers);
    check(rNew, { 'new-episodes 200': (r) => r.status === 200 });
  } else if (roll < 55) {
    // 25%: Social Feed & Profile
    const rFeed = recordGet(`${BASE}/api/v1/community/posts?post_type=social&page=1&per_page=20`, 'community_posts', headers);
    check(rFeed, { 'community posts 200': (r) => r.status === 200 });

    const rTiers = recordGet(`${BASE}/api/v1/community/tier-lists?scope=community&limit=20&offset=0`, 'tier_lists', headers);
    check(rTiers, { 'tier-lists 200': (r) => r.status === 200 });

    const rTags = recordGet(`${BASE}/api/v1/community/hashtags/suggest?q=an`, 'hashtag_suggest', headers);
    check(rTags, { 'hashtag suggest 200': (r) => r.status === 200 });
  } else if (roll < 70) {
    // 15%: Search & Autocomplete (must stay read-only without DB write storms)
    const rSearch = recordGet(`${BASE}/api/v1/search?q=frieren&filter_18_plus=true`, 'search', headers);
    check(rSearch, { 'search 200': (r) => r.status === 200 });

    const rSug = recordGet(`${BASE}/api/v1/search/suggestions?q=fri`, 'search_suggest', headers);
    check(rSug, { 'search suggestions 200': (r) => r.status === 200 });
  } else if (roll < 80) {
    // 10%: Authenticated mutations (profile/watchlist stats or refresh read check)
    if (data.userToken) {
      const rStats = recordGet(`${BASE}/api/v1/watchlist/stats`, 'watchlist_stats', headers);
      check(rStats, { 'watchlist stats 200': (r) => r.status === 200 });
    } else {
      const rUpcoming = recordGet(`${BASE}/api/v1/anime/upcoming`, 'upcoming', headers);
      check(rUpcoming, { 'upcoming 200': (r) => r.status === 200 });
    }
  } else if (roll < 90) {
    // 10%: Notifications polling & optional Watch Party WS heartbeat
    if (data.userToken) {
      const rNotif = recordGet(`${BASE}/api/v1/notifications`, 'notifications', headers);
      check(rNotif, { 'notifications 200': (r) => r.status === 200 });

      if (WATCH_ROOM_ID) {
        const wsBase = BASE.replace(/^http/i, 'ws');
        const wsRes = ws.connect(`${wsBase}/api/v1/community/watch-party/rooms/${WATCH_ROOM_ID}/ws`, {}, (socket) => {
          socket.on('open', () => {
            socket.send(JSON.stringify({ type: 'auth', token: data.userToken }));
          });
          socket.on('message', (msg) => {
            if (msg.includes('"authed"')) {
              wsConnectSuccess.add(1);
              socket.send(JSON.stringify({ type: 'ping' }));
            } else if (msg.includes('"pong"')) {
              socket.close();
            }
          });
          socket.setTimeout(() => socket.close(), 3000);
        });
        check(wsRes, { 'ws status 101': (r) => r && r.status === 101 });
      }
    } else {
      const rSched = recordGet(`${BASE}/api/v1/anime/schedule?day_offset=0`, 'airing_schedule', headers);
      check(rSched, { 'schedule 200': (r) => r.status === 200 });
    }
  } else if (roll < 95) {
    // 5%: System readiness / feature flags health
    const rFlags = recordGet(`${BASE}/api/v1/system/flags`, 'system_flags', headers);
    check(rFlags, { 'flags 200': (r) => r.status === 200 });
  } else {
    // 5%: Admin read endpoints (if token supplied)
    if (ADMIN_TOKEN) {
      const adminHdr = getHeaders(ADMIN_TOKEN);
      const rOverview = recordGet(`${BASE}/api/v1/admin/analytics/overview`, 'admin_analytics', adminHdr);
      check(rOverview, { 'admin overview 200': (r) => r.status === 200 });
    } else {
      const rHealth = recordGet(`${BASE}/health`, 'health', headers);
      check(rHealth, { 'health 200': (r) => r.status === 200 });
    }
  }

  sleep(0.5);
}

export function mutationBurstFlow(data) {
  if (!data.userToken) {
    fail('K6_PROFILE=mutation_burst requires STAGING_USER and STAGING_PASS.');
  }
  const headers = { ...getHeaders(data.userToken), 'Content-Type': 'application/json' };
  const targetPost = Number(__ENV.STAGING_POST_ID || '1');
  const res = http.post(
    `${BASE}/api/v1/community/posts/${targetPost}/interact`,
    JSON.stringify({ kind: 'like' }),
    { headers, tags: { kind: 'write', route: 'post_interact' } }
  );
  writeDuration.add(res.timings.duration);
  check(res, { 'post interact ok': (r) => r.status >= 200 && r.status < 300 });
  sleep(0.2);
}
