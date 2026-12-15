# CHANGELOG

## 2026.12.15.12.17

- Self-host TypeitJS (8.8.7) instead of loading it from unpkg, served through Hugo with a fingerprinted filename
- Add `make update-typeit` and `tools/update-typeit.sh` to update TypeitJS, verifying the npm release against the registry's SHA-512 checksum

## 2026.12.14.21.56

- Bump Pagefind version to 1.6.0
- Bump TypeitJS version to 8.8.7 and add a subresource integrity hash to its script tag
- Bump `actions/checkout` to v7 in the deploy workflow

## 2026.12.12.23.02

- Bump Hugo version to v0.172.1
- Upgrade theme to the plain CSS version (no Sass needed), with the new template structure and fixes for Hugo v0.170+
- Replace deprecated `languageCode` with `locale`
- Fix duplicate About and Terms pages caused by aliases pointing at their own URLs

## 2026.08.24.23.20

- Add "Find your terminal" post on running a framework-free zsh setup and the supply-chain/attack-surface tradeoffs of frameworks

## 2026.08.13.00.44

- Add Bastion post covering the ec2-spot-bastion CloudFormation setup, SSM access, and SSH over SSM

## 2026.02.18.00.00

- Bump Hugo version to v0.156.0
- Edit contact page functionality
- Add better control for sharing buttons (enable/disable)
- Add dedicated TyC page

## 2026.02.17.00.28

- Implementing simple [Pagefind](https://github.com/pagefind/pagefind) search
- Add Pagefind custom CSS with theme-aware styling
- Configure Pagefind UI variables for light and dark themes using [data-theme] selector
- Customize search UI colors, borders, and styling to match site design

## 2026.02.11.20.00

- Fix navigation header positioning issue when zooming out
- Add custom CSS override to make header sticky across all pages
- Remove inline styles from blog list template that interfered with header positioning

## 2026.02.11.17.53

- Add GenAI context file for project documentation
- Implement embedded site capability, using iFrame with anchor link scrolling
- Add iFrame security enhancements to prevent external navigation
- Migrate build process to Makefile
- Add category validation script to maintain taxonomy consistency
- Add image metadata finalization script
- Implement image resizing at build time for performance
- Update Hugo CLI installation and pin a specific version.
- Upgrade theme version
- Bump TypeitJS version
- Enhance image quality and update multiple images
- Move media files to assets directory
- Make list images clickable
- Improve bio section
- Improve centering and layout fixes
- Improve grammar and text in various posts
