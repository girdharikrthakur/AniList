import AxeBuilder from '@axe-core/playwright';
import { expect, test, type Page, type Route } from '@playwright/test';

async function fulfillJson(route: Route, body: unknown, status = 200) {
  await route.fulfill({
    status,
    contentType: 'application/json',
    body: JSON.stringify(body),
  });
}

async function installAdminApiMocks(page: Page, authenticated: boolean) {
  await page.route('**/api/v1/**', async (route) => {
    const req = route.request();
    const url = new URL(req.url());
    const p = url.pathname;

    if (!authenticated) {
      if (p.endsWith('/auth/me') || p.endsWith('/auth/refresh')) {
        return fulfillJson(route, { detail: 'Not authenticated' }, 401);
      }
      return fulfillJson(route, {});
    }

    if (p.endsWith('/auth/me')) {
      return fulfillJson(route, {
        id: 1,
        email: 'admin@anitrack.local',
        username: 'superadmin',
        role: 'super_admin',
        is_pro: true,
        is_active: true,
        is_verified: true,
        is_two_factor_enabled: false,
        permissions: ['*'],
      });
    }

    if (p.endsWith('/admin/analytics/overview')) {
      return fulfillJson(route, {
        total_users: 1200,
        active_users_24h: 340,
        total_anime: 4500,
        total_watchlist_entries: 9800,
        total_ratings: 4100,
        total_posts: 620,
        recent_sync_errors: 0,
        pending_reports: 2,
      });
    }

    if (
      p.endsWith('/admin/analytics/behavior') ||
      p.endsWith('/admin/analytics/behaviour')
    ) {
      return fulfillJson(route, {
        days: 30,
        total_events: 1500,
        unique_users: 420,
        events_by_category: [],
        top_actions: [],
        daily_series: [],
        items: [],
        total: 0,
        page: 1,
        total_pages: 1,
      });
    }

    if (p.endsWith('/admin/analytics/creator-opportunities')) {
      return fulfillJson(route, { items: [], total: 0 });
    }

    if (p.endsWith('/admin/analytics/users')) {
      return fulfillJson(route, {
        total_users: 1200,
        verified_users: 980,
        pro_users: 140,
        active_7d: 510,
        items: [],
      });
    }

    if (p.includes('/admin/catalog/reverify')) {
      return fulfillJson(route, {
        running: false,
        processed: 0,
        total: 0,
        updated: 0,
        errors: 0,
      });
    }

    if (p.includes('/admin/catalog/integrity')) {
      return fulfillJson(route, {
        total_anime: 4500,
        missing_covers: 0,
        missing_banners: 0,
        stale_metadata: 0,
        running: false,
      });
    }

    if (p.endsWith('/admin/catalog') || p.endsWith('/admin/anime')) {
      return fulfillJson(route, {
        items: [
          {
            id: 1,
            anilist_id: 21,
            title_romaji: 'One Piece',
            title_english: 'One Piece',
            format: 'TV',
            status: 'RELEASING',
            season_year: 1999,
            episodes: 1122,
            avg_score: 8.7,
            genres: ['Action', 'Adventure'],
          },
        ],
        total: 1,
        page: 1,
        per_page: 24,
        total_pages: 1,
      });
    }

    if (p.endsWith('/admin/users')) {
      return fulfillJson(route, {
        items: [
          {
            id: 10,
            email: 'member@anitrack.local',
            username: 'otaku_member',
            role: 'user',
            is_pro: false,
            is_active: true,
            is_verified: true,
            is_two_factor_enabled: false,
            permissions: [],
            has_custom_permissions: false,
            watchlist_count: 18,
            ratings_count: 11,
            country_code: 'US',
            created_at: '2026-01-01T00:00:00Z',
          },
        ],
        total: 1,
        page: 1,
        per_page: 25,
        total_pages: 1,
      });
    }

    if (p.endsWith('/admin/permissions/catalog')) {
      return fulfillJson(route, {
        roles: ['user', 'moderator', 'editor', 'admin', 'super_admin'],
        role_defaults: { super_admin: ['*'], admin: ['*'], user: [] },
        groups: [],
        permissions: [],
      });
    }

    if (p.endsWith('/admin/settings')) {
      return fulfillJson(route, {
        settings: [
          {
            key: 'enable_community_feed',
            value: true,
            description: 'Enable community feed',
          },
        ],
      });
    }

    if (p.endsWith('/admin/curations')) {
      return fulfillJson(route, { items: [], trash_count: 0 });
    }

    if (p.endsWith('/admin/reports')) {
      return fulfillJson(route, {
        items: [],
        total: 0,
        page: 1,
        per_page: 25,
        total_pages: 1,
        summary: { open: 0, resolved: 0, dismissed: 0 },
      });
    }

    if (p.endsWith('/admin/goblin/overview')) {
      return fulfillJson(route, {
        tabs: [],
        sections: [],
        entries: [],
        cases: [],
        stories: [],
        flags: {},
      });
    }

    if (p.endsWith('/admin/content-studio/overview')) {
      return fulfillJson(route, {
        opportunities_count: 0,
        drafts_count: 0,
        scheduled_count: 0,
        published_count: 0,
        avg_score: 0,
      });
    }

    if (p.endsWith('/admin/content-studio/settings')) {
      return fulfillJson(route, {
        weights: {
          internal_interest: 25,
          momentum: 20,
          external_signals: 20,
          content_gap: 15,
          search_interest: 10,
          freshness: 10,
        },
        target_audience: 'general',
        min_opportunity_score: 60,
        auto_fact_check: true,
      });
    }

    if (
      p.includes('/admin/content-studio/') ||
      p.includes('/admin/posts-studio/') ||
      p.includes('/admin/community/') ||
      p.includes('/admin/sync/') ||
      p.includes('/admin/services/')
    ) {
      return fulfillJson(route, {
        items: [],
        total: 0,
        page: 1,
        total_pages: 1,
        services: [],
        logs: [],
      });
    }

    return fulfillJson(route, { items: [], total: 0 });
  });
}

async function expectNoCriticalOrSeriousAxeViolations(
  page: Page,
  contextLabel: string
) {
  const results = await new AxeBuilder({ page })
    .withTags(['wcag2a', 'wcag2aa', 'wcag21aa'])
    .analyze();

  const severe = results.violations.filter(
    (v) => v.impact === 'critical' || v.impact === 'serious'
  );

  expect(
    severe,
    `[${contextLabel}] axe-core violations:\n` +
      severe
        .map(
          (v) =>
            `- (${v.impact}) ${v.id}: ${v.help}\n  nodes: ${v.nodes
              .map((n) => n.target.join(' '))
              .join(' | ')}`
        )
        .join('\n')
  ).toEqual([]);
}

test.describe('admin-web WCAG AA axe-core & Keyboard Focus Audit', () => {
  test('unauthenticated LoginPage passes axe-core without critical or serious violations', async ({
    page,
  }) => {
    await installAdminApiMocks(page, false);
    await page.goto('/');
    await page.waitForSelector('input[type="email"], input[id="email"]', {
      timeout: 10_000,
    });
    await expectNoCriticalOrSeriousAxeViolations(page, 'LoginPage');
  });

  test('authenticated routes pass axe-core and dialogs enforce Escape & Tab focus trapping', async ({
    page,
  }) => {
    await installAdminApiMocks(page, true);
    await page.goto('/#overview');
    await page.waitForSelector('header button[aria-label="Customize Workspace and Theme"]', {
      timeout: 10_000,
    });

    const routeHashes = [
      'overview',
      'catalog',
      'users',
      'discover',
      'curations',
      'goblin-studio',
      'content-studio',
      'posts',
      'reports',
      'services',
      'settings',
    ];

    for (const hash of routeHashes) {
      await page.goto(`/#${hash}`);
      await page.waitForTimeout(250);
      await expectNoCriticalOrSeriousAxeViolations(page, `route:#${hash}`);
    }

    // Keyboard focus trap + Escape restoration test on ThemeCustomizerModal
    const trigger = page.locator(
      'button[aria-label="Customize Workspace and Theme"]'
    );
    await trigger.focus();
    await trigger.click();

    const dialog = page.locator('[role="dialog"]').last();
    await expect(dialog).toBeVisible();
    await expect(dialog).toHaveAttribute('aria-modal', 'true');
    const labelledBy = await dialog.getAttribute('aria-labelledby');
    expect(labelledBy).toBeTruthy();

    // Allow drawer slide/backdrop fade transition to reach full opacity before pixel contrast check
    await page.waitForTimeout(350);
    await expectNoCriticalOrSeriousAxeViolations(page, 'ThemeCustomizerModal');

    // Tab several times and ensure focus stays inside the modal dialog
    for (let i = 0; i < 6; i++) {
      await page.keyboard.press('Tab');
      const focusInsideDialog = await dialog.evaluate((el) =>
        el.contains(document.activeElement)
      );
      expect(focusInsideDialog).toBe(true);
    }

    // Escape closes modal and restores focus to trigger
    await page.keyboard.press('Escape');
    await expect(dialog).toBeHidden();
    const returnedToTrigger = await trigger.evaluate(
      (el) => document.activeElement === el
    );
    expect(returnedToTrigger).toBe(true);
  });
});
