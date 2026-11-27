# Product image storage

Product images are accepted only through the authenticated administration API. The browser never receives object-store credentials and cannot register an arbitrary public URL.

## Required adapter contract

The production runtime supplies an `objectStorage` adapter to `buildApp` with two asynchronous methods:

- `createUploadAuthorization(input)` creates a ten-minute, checksum-bound HTTPS upload authorization. It returns `storageKey`, `uploadUrl`, `method`, required `headers`, and `expiresAt`. The key must begin with `products/{productId}/`.
- `verifyObject(input)` reads authoritative object metadata after upload. It returns `exists`, `checksumSha256`, `contentType`, and `sizeBytes`.

The storage policy must reject public writes, enforce TLS, enable encryption at rest and object versioning, retain access logs, and permit upload only through short-lived signed requests. Registration fails unless the stored checksum and media type match and the object is between 1 byte and 15 MiB.

## Staff workflow

1. Hash the genuine source image with SHA-256 and determine its media type and byte size.
2. Request `POST /v1/admin/products/{productId}/image-uploads`.
3. Upload the exact bytes using the returned method, URL, and required headers before expiry.
4. Register image dimensions, accessible alt text, role, position, storage key, and checksum using `POST /v1/admin/products/{productId}/images`.
5. An owner visually compares the stored image with the genuine supplied product and sets `ownerVerified: true` through the same governed endpoint.
6. Only an owner can approve and publish the complete product after every publication check passes.

If the adapter is absent, upload authorization and image registration return `503`; metadata is never accepted optimistically.
