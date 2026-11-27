# Production quality-assurance evidence

Automated tests prove application invariants, but they do not prove appearance, network performance, assistive-technology behavior or provider workflows on real devices. Record the tester, date, build digest, browser/device and evidence link for every launch run. Do not mark a row passed from source inspection alone.

## Mobile and responsive matrix

Test the home page, search, product detail, cart, checkout, payment return and private order status at minimum on:

- iPhone Safari at 320, 375 and 430 CSS pixels;
- Android Chrome at 360 and 412 CSS pixels;
- tablet Safari or Chrome at 768 CSS pixels;
- desktop Chrome, Safari and Firefox at 1280 CSS pixels or wider;
- 200% browser zoom and landscape orientation where supported.

For each journey verify there is no unintended horizontal page scroll, clipped text, overlapping fixed navigation, obscured form control, layout jump caused by images, inaccessible dialog content or touch target smaller than 44 by 44 CSS pixels. Test slow 4G with an empty cache and a returning visit. Confirm the first hero remains readable before web fonts load and that secondary hero images are not fetched at high priority.

## Performance evidence

Capture Lighthouse mobile reports against the release candidate, not a local file URL. Record Core Web Vitals from the selected production monitoring service after launch. Initial release-candidate targets are:

- Largest Contentful Paint at or below 2.5 seconds;
- Cumulative Layout Shift at or below 0.1;
- Interaction to Next Paint at or below 200 milliseconds where field data is available;
- no failed requests, mixed content, render-blocking application scripts or oversized uncompressed responses;
- correctly cached immutable media and no-cache HTML/application entry points.

A failed target requires a documented fix or explicit owner-approved launch exception. Lab scores alone do not prove field performance.

## Accessibility evidence

Run automated accessibility checks and complete keyboard-only and screen-reader journeys. Verify visible focus, logical heading order, meaningful image alternatives, labelled controls, announced cart and error states, focus containment/restoration for dialogs, reduced-motion behavior, colour contrast and operation without hover. Test VoiceOver on Safari and TalkBack on Chrome for the catalogue-to-order journey.

## Commerce and failure paths

Use provider sandboxes and approved low-value live transactions to verify payment success, rejection, abandonment, duplicate webhook delivery, delayed webhook delivery, notification retry, cart expiry, reservation release, unavailable stock during checkout, mixed-currency rejection and order-status access denial with an invalid token. Confirm customer-visible totals equal the database order ledger after every path.

## Evidence retention

Attach screenshots, reports, request IDs and provider references to the release record without customer personal data or access tokens. Store the release image digest, schema version, smoke-test output, backup-restore result and rollback decision with the same record.
