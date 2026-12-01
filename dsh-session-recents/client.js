/**
 * Browser half: a light recency bar in the leading 16px cell of each sidebar
 * Session row.
 *
 * The row offers that cell to `sidebar.session.row.leading` only while its own
 * status is idle; running work, a pending interaction, a finished-but-unviewed
 * reminder, an archived row and the blank New Session row keep the cell blank.
 * The mark therefore never competes with a status dot.
 *
 * Data comes from the client's own Session catalog (`ctx.sessions.list`): one
 * selector hook per row reads that row's `updatedAt`, so a list change only
 * re-renders the rows whose last-activity time changed.
 *
 * Tiers use the browser's local calendar day:
 *   - today      → green
 *   - yesterday  → blue
 *   - last 7 days (before yesterday) → indigo
 *   - older      → gray
 * A Session whose last-activity time is unknown renders nothing.
 */
window.__ModuleLoader__.load({
  id: 'dsh-session-recents',
  factory(require) {
    const React = require('react');
    const h = React.createElement;

    /** Locale namespace owned by this plugin. */
    const NS = 'session.recents';
    /** Rolling window, in local days, of the indigo tier. */
    const WEEK_DAYS = 7;

    /**
     * Bar fill per tier. The bar keeps one shape (3px × 14px) and one opacity;
     * the hue alone carries the age, so nothing has to be compared on a
     * fine-grained scale. Every value names an alias token the theme defines for
     * both themes, with a fallback that degrades to the neutral label color if
     * a token ever disappears.
     */
    const BAR_COLOR = {
      // Fresh: the success green.
      today: 'var(--dsw-alias-state-success-primary, var(--dsw-alias-brand-primary))',
      // Yesterday: the blue business accent.
      yesterday: 'var(--dsw-alias-state-business-primary, var(--dsw-alias-brand-primary))',
      // Earlier this week: the indigo/violet accent.
      week: 'var(--dsw-alias-state-done-primary, var(--dsw-alias-label-secondary))',
      // Older than the window: the tertiary label gray the host also uses for ambient row marks.
      older: 'var(--dsw-alias-label-tertiary, var(--dsw-alias-label-secondary))',
    };

    /** Localized mark copy; missing locales fall back to English at lookup time. */
    const DICTIONARIES = {
      zh: {
        'mark.today': '最近活跃：今天',
        'mark.yesterday': '最近活跃：昨天',
        'mark.week': '最近活跃：近 7 天',
        'mark.older': '最近活跃：更早',
      },
      en: {
        'mark.today': 'Recently active: today',
        'mark.yesterday': 'Recently active: yesterday',
        'mark.week': 'Recently active: within 7 days',
        'mark.older': 'Recently active: earlier',
      },
    };

    /**
     * Start of one local calendar day, as epoch milliseconds.
     * @param now - epoch milliseconds to anchor the calculation.
     * @param offsetDays - day offset from `now`'s calendar day (negative = past).
     * @returns the local midnight of that day.
     */
    function dayStart(now, offsetDays) {
      const date = new Date(now);
      return new Date(date.getFullYear(), date.getMonth(), date.getDate() + offsetDays).getTime();
    }

    /**
     * Recency tier of one last-activity instant.
     * @param updatedAt - epoch milliseconds from the Session summary.
     * @param now - epoch milliseconds at render.
     * @returns the tier name, or undefined when the row conveys no time.
     */
    function tierOf(updatedAt, now) {
      if (!(updatedAt > 0)) return undefined;
      // A clock that lags the Host would report a small negative age; any
      // instant inside today's calendar day is the freshest tier either way.
      if (updatedAt >= dayStart(now, 0)) return 'today';
      if (updatedAt >= dayStart(now, -1)) return 'yesterday';
      if (updatedAt >= dayStart(now, -WEEK_DAYS)) return 'week';
      return 'older';
    }

    /** Accessible and tooltip text of the bar. */
    function labelOf(tier, t) {
      return t('mark.' + tier);
    }

    /**
     * Render one Session row's recency bar.
     * @param props.sessionId - Session this row shows (owner prop).
     * @param props.useRecency - selector hook over the client Session catalog.
     * @param props.t - locale seat of the registration namespace.
     * @returns the bar, or nothing when the row has no known time.
     */
    function RecencyMark(props) {
      const { sessionId, useRecency, t } = props;
      const updatedAt = useRecency((state) => {
        const row = state.byId[sessionId];
        return row === undefined ? 0 : row.updatedAt;
      });
      const tier = tierOf(updatedAt, Date.now());
      if (tier === undefined) return null;
      const label = labelOf(tier, t);
      return h(
        'span',
        {
          className: 'dsh-session-recents-mark',
          'data-session-recents': tier,
          title: label,
          style: {
            flex: 'none',
            display: 'inline-flex',
            alignItems: 'center',
            justifyContent: 'center',
            width: 16,
            height: 20,
          },
        },
        h('span', {
          key: 'bar',
          'aria-hidden': true,
          style: {
            width: 3,
            // One fixed shape: the hue alone carries the age.
            height: 14,
            borderRadius: 1.5,
            background: BAR_COLOR[tier],
          },
        }),
        h(
          'span',
          {
            key: 'label',
            style: {
              position: 'absolute',
              width: 1,
              height: 1,
              overflow: 'hidden',
              clip: 'rect(0 0 0 0)',
              whiteSpace: 'nowrap',
            },
          },
          label,
        ),
      );
    }

    return {
      inject: ['slots', 'locale', 'sessions'],
      apply(ctx) {
        ctx.effect(() => ctx.locale.register(NS, DICTIONARIES), 'session-recents: dictionaries');
        ctx.slots.inject('sidebar.session.row.leading', () =>
          ctx.slots.register(
            {
              name: 'sidebar.session.row.leading',
              id: 'session-recents-mark',
              order: 10,
              locale: NS,
              inject: () => ({ hooks: { recency: ctx.sessions.list } }),
            },
            RecencyMark,
          ),
        );
      },
    };
  },
});
