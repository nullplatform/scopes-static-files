# Changelog

## [4.4.2](https://github.com/nullplatform/scopes-static-files/compare/v4.4.1...v4.4.2) (2026-12-16)


### Bug Fixes

* **deps:** bump nullplatform/scopes/worker-bridge from 2.0.7 to 2.0.9 ([#88](https://github.com/nullplatform/scopes-static-files/issues/88)) ([974388d](https://github.com/nullplatform/scopes-static-files/commit/974388d786fbd713802be57c73b057c1b90d12b5))

## [4.4.1](https://github.com/nullplatform/scopes-static-files/compare/v4.4.0...v4.4.1) (2026-12-09)


### Bug Fixes

* **deps:** update dependency opentofu/opentofu to v1.13.11 ([#87](https://github.com/nullplatform/scopes-static-files/issues/87)) ([27707fc](https://github.com/nullplatform/scopes-static-files/commit/27707fcf0fcbe365910fa5702b0e53b4dca4b766))

## [4.4.0](https://github.com/nullplatform/scopes-static-files/compare/v4.3.0...v4.4.0) (2026-12-09)


### Features

* **gcp:** add the Cloud CDN distribution layer ([a5560ac](https://github.com/nullplatform/scopes-static-files/commit/a5560ac5c35757d67687ff68c756feabadf69b55))
* **gcp:** add the Cloud DNS network layer ([24e84a8](https://github.com/nullplatform/scopes-static-files/commit/24e84a83a8ab14e40d1fafc16677312756b36039))
* **gcp:** add the GCP provider layer and the cloud_cdn lifecycle ([72508f0](https://github.com/nullplatform/scopes-static-files/commit/72508f0c0a6f32cd5a4c7e5dfa8fa7522512fbd5))
* **gcp:** add the GCP requirements module ([127cd9a](https://github.com/nullplatform/scopes-static-files/commit/127cd9a3c7ec2a5eb0a15973fd8833f45c8c3c81))
* **gcp:** attach an optional Cloud Armor edge policy to the backend bucket ([2e0fc59](https://github.com/nullplatform/scopes-static-files/commit/2e0fc59c35bb4bc4e47921ac7efc55a196798d7b))
* **gcp:** GCP support with Cloud DNS and Cloud CDN ([a9c606c](https://github.com/nullplatform/scopes-static-files/commit/a9c606caf578c3693067b0cbd39692cee1383575))
* **gcp:** list the scope's load balancer as its instance ([2f22320](https://github.com/nullplatform/scopes-static-files/commit/2f22320e9f2ed6dd7ef7d2ddd155a63ae3cb7beb))
* **gcp:** report a placeholder instance for GCP scopes ([11f35a1](https://github.com/nullplatform/scopes-static-files/commit/11f35a1ae71c23b95bb62e778283566924cfe484))
* **gcp:** serve build-addressed files from their own build folder ([0f13227](https://github.com/nullplatform/scopes-static-files/commit/0f132274aa270eaf813b31c03e2589caee1fc97c))
* **scope:** give new scopes their asset name ([c772692](https://github.com/nullplatform/scopes-static-files/commit/c772692c9e617f723410cb134cea035787525772))


### Bug Fixes

* **gcp:** drop resource tags without a value from the labels ([90e7142](https://github.com/nullplatform/scopes-static-files/commit/90e71422124a1bc340c33ad4e40f83c4d90a881b))
* **gcp:** drop the assets bucket read grant and use neutral test values ([c2b9e15](https://github.com/nullplatform/scopes-static-files/commit/c2b9e1515f7418dc1d44b62d974ca1dacdb8657f))
* **gcp:** drop the files route the load balancer rejects ([9a20b94](https://github.com/nullplatform/scopes-static-files/commit/9a20b94a38a1c1032c3c5b6a768154c0028bcbaf))
* **gcp:** grant the agent read access to the assets bucket metadata ([740af80](https://github.com/nullplatform/scopes-static-files/commit/740af80cc1c8707c2be3c5533a70c23ce6271b4f))
* **gcp:** keep the page whole while a deployment propagates ([1e10cea](https://github.com/nullplatform/scopes-static-files/commit/1e10ceaa4b1f4e0480c1635e3b9e473350c86b7f))
* **gcp:** keep the SPA fallback off files and default the TTLs to 5 s ([a4b0aaf](https://github.com/nullplatform/scopes-static-files/commit/a4b0aaf14431dd38e68794c5a370fbc2dc7ab0df))
* **gcp:** list instances from the platform's instances request ([711f2d0](https://github.com/nullplatform/scopes-static-files/commit/711f2d0af2f6bbd2959580dea29b491da4e928ab))
* **gcp:** serve client-side routes without the 404 fallback ([8169974](https://github.com/nullplatform/scopes-static-files/commit/8169974326aecb533744d3af02e933ccdefe3c8f))
* **gcp:** serve the home page directly and invalidate on every deployment ([4188c01](https://github.com/nullplatform/scopes-static-files/commit/4188c01cf369da669c19347369b15f24aa24f4d7))
* **gcp:** use a short edge TTL instead of shared assets ([e125294](https://github.com/nullplatform/scopes-static-files/commit/e12529461a945b7c2b2d4799539a247c4c29e723))

## [4.3.0](https://github.com/nullplatform/scopes-static-files/compare/v4.2.0...v4.3.0) (2026-11-23)


### Features

* **package:** publish the scope as a global package ([49b2474](https://github.com/nullplatform/scopes-static-files/commit/49b2474aee820f6016f95c0dfe55a9a5540d6d97))
* **package:** publish the scope as a global package ([a73dca5](https://github.com/nullplatform/scopes-static-files/commit/a73dca5689c733adf200bb83fba8e2535ae09c4a))

## [4.2.0](https://github.com/nullplatform/scopes-static-files/compare/v4.1.5...v4.2.0) (2026-11-16)


### Features

* **specs:** add mx-central-1 to AWS regions ([47b86d6](https://github.com/nullplatform/scopes-static-files/commit/47b86d6052b834d224d45f207667f8db713290e3))
* **specs:** add mx-central-1 to AWS regions ([60aecad](https://github.com/nullplatform/scopes-static-files/commit/60aecad645f08f1c5db95006aebad162ede52ea3))

## [4.1.5](https://github.com/nullplatform/scopes-static-files/compare/v4.1.4...v4.1.5) (2026-11-16)


### Bug Fixes

* **deps:** update dependency opentofu/opentofu to v1.13.9 ([#78](https://github.com/nullplatform/scopes-static-files/issues/78)) ([6cd4076](https://github.com/nullplatform/scopes-static-files/commit/6cd4076be955425af64db84fc1f223e9fe19166d))

## [4.1.4](https://github.com/nullplatform/scopes-static-files/compare/v4.1.3...v4.1.4) (2026-11-02)


### Bug Fixes

* **deps:** update dependency opentofu/opentofu to v1.13.2 ([#73](https://github.com/nullplatform/scopes-static-files/issues/73)) ([fee3711](https://github.com/nullplatform/scopes-static-files/commit/fee37115c511b936ef3bb40625bf8a699a0715ae))

## [4.1.3](https://github.com/nullplatform/scopes-static-files/compare/v4.1.2...v4.1.3) (2026-11-02)


### Bug Fixes

* **deps:** bump nullplatform/scopes/worker-bridge from 2.0.6 to 2.0.7 ([#72](https://github.com/nullplatform/scopes-static-files/issues/72)) ([49d41f0](https://github.com/nullplatform/scopes-static-files/commit/49d41f0e73be3a056b2e95e09c6c9b00fff88b9b))

## [4.1.2](https://github.com/nullplatform/scopes-static-files/compare/v4.1.1...v4.1.2) (2026-10-26)


### Bug Fixes

* **deps:** bump nullplatform/scopes/worker-bridge from 2.0.3 to 2.0.6 ([2d00caa](https://github.com/nullplatform/scopes-static-files/commit/2d00caa01847a84a12cb6ff96e6fa8b373b43b72))
* **deps:** bump nullplatform/scopes/worker-bridge from 2.0.3 to 2.0.6 ([2ba17e5](https://github.com/nullplatform/scopes-static-files/commit/2ba17e54f7a88716813df46b315b3809b5756c9d))

## [4.1.1](https://github.com/nullplatform/scopes-static-files/compare/v4.1.0...v4.1.1) (2026-10-16)


### Bug Fixes

* **deps:** bump nullplatform/scopes/worker-bridge from 2.0.1 to 2.0.3 ([#67](https://github.com/nullplatform/scopes-static-files/issues/67)) ([14ac3e1](https://github.com/nullplatform/scopes-static-files/commit/14ac3e1674a629b351b8ff2e9e4a78a9cf3ce58e))

## [4.1.0](https://github.com/nullplatform/scopes-static-files/compare/v4.0.2...v4.1.0) (2026-10-06)


### Features

* run the worker image as a non-root user ([3f37552](https://github.com/nullplatform/scopes-static-files/commit/3f37552fb737538de25fb3467b4d9befa6fff8c3))
* run the worker image as a non-root user ([4eb3837](https://github.com/nullplatform/scopes-static-files/commit/4eb38370509469a9f3744d18cb9ae8c68748dbe1))

## [4.0.2](https://github.com/nullplatform/scopes-static-files/compare/v4.0.1...v4.0.2) (2026-10-02)


### Bug Fixes

* **deps:** bump nullplatform/scopes/worker-bridge from 1.1.1 to 2.0.1 ([#58](https://github.com/nullplatform/scopes-static-files/issues/58)) ([3ecab1d](https://github.com/nullplatform/scopes-static-files/commit/3ecab1dc802e8e1557ccba31cf43e4e14c07ca98))

## [4.0.1](https://github.com/nullplatform/scopes-static-files/compare/v4.0.0...v4.0.1) (2026-10-02)


### Bug Fixes

* **deps:** update dependency opentofu/opentofu to v1.13.1 ([#60](https://github.com/nullplatform/scopes-static-files/issues/60)) ([674aac8](https://github.com/nullplatform/scopes-static-files/commit/674aac815abc92a6110cc499885535a67282aa49))

## [4.0.0](https://github.com/nullplatform/scopes-static-files/compare/v3.0.2...v4.0.0) (2026-10-02)


### ⚠ BREAKING CHANGES

* **scope:** on Azure, create-scope now creates the Front Door resources and needs distribution.azure_assets_storage_account; delete-scope destroys them and delete-deployment no longer destroys anything.

### Features

* **distribution:** front door setup without an asset in scope phases ([0357612](https://github.com/nullplatform/scopes-static-files/commit/0357612061d959302444e6eeb6efb3c1fe228f8f))
* **install:** pass the assets storage account to the azure scope configuration ([f749287](https://github.com/nullplatform/scopes-static-files/commit/f749287849ffa17ef94b6682e1f1ed3a9b0bc9f4))
* **scope:** front door resources follow the scope lifecycle on azure ([0728414](https://github.com/nullplatform/scopes-static-files/commit/0728414304cfae5d3cf5e135f4a2fd01530e2859))
* **scope:** resolve the tofu action from workflow phase and distribution ([8274574](https://github.com/nullplatform/scopes-static-files/commit/827457477d810bcecb91b0ef1798f9bec55456f2))
* **scope:** skip layers, modules and tofu when the phase has nothing to do ([7f3fc4d](https://github.com/nullplatform/scopes-static-files/commit/7f3fc4d37c5fa08586b9d9da3a32c959d1421f2d))


### Bug Fixes

* **distribution:** delete a scope without the assets storage account ([8e932b9](https://github.com/nullplatform/scopes-static-files/commit/8e932b9c4cbe9838ad677d19a5cbd83fd072d0a2))
* **network:** do not patch the scope domain while destroying ([74ad28e](https://github.com/nullplatform/scopes-static-files/commit/74ad28e0775ffdcdf33ea52c6ba27244f847d7f5))
* **scope:** assume the aws role only when the phase runs tofu ([15c489a](https://github.com/nullplatform/scopes-static-files/commit/15c489a47470df4edb3c383eb4c5a8a02b3dded2))
* **scope:** keep update-scope a no-op until it can preserve the origin path ([56dcbf9](https://github.com/nullplatform/scopes-static-files/commit/56dcbf9277848db4d9112d53c1c0a283cf150644))

## [3.0.2](https://github.com/nullplatform/scopes-static-files/compare/v3.0.1...v3.0.2) (2026-09-30)


### Bug Fixes

* read the Front Door validation token back after the custom domain is applied ([#56](https://github.com/nullplatform/scopes-static-files/issues/56)) ([533e6a4](https://github.com/nullplatform/scopes-static-files/commit/533e6a476d27bc9478cecfc221fa1dae1cb42ebb))

## [3.0.1](https://github.com/nullplatform/scopes-static-files/compare/v3.0.0...v3.0.1) (2026-09-30)


### Bug Fixes

* drop the claim that a managed certificate slows the first deployment ([#54](https://github.com/nullplatform/scopes-static-files/issues/54)) ([1919f12](https://github.com/nullplatform/scopes-static-files/commit/1919f127e7b4c967a00537100dc1016beef506ca))

## [3.0.0](https://github.com/nullplatform/scopes-static-files/compare/v2.0.0...v3.0.0) (2026-09-29)


### ⚠ BREAKING CHANGES

* the module now requires azurerm >= 4.15, < 5.0 (was >= 3.117, < 5.0). The identity block on azurerm_cdn_frontdoor_profile only exists from azurerm 4.15, and the schema is checked even while the block is off, so stacks on azurerm 3.x or 4.0-4.14 must upgrade the provider or stay on v2.x of this module.

### Features

* customer certificate from Key Vault for Front Door custom domains ([#52](https://github.com/nullplatform/scopes-static-files/issues/52)) ([c0d6b86](https://github.com/nullplatform/scopes-static-files/commit/c0d6b86ebbde6aaa94c77624e597fd48c180f95e))

## [2.0.0](https://github.com/nullplatform/scopes-static-files/compare/v1.1.5...v2.0.0) (2026-09-29)


### ⚠ BREAKING CHANGES

* **distribution:** azure_distribution no longer accepts blob-cdn. Azure CDN Standard from Microsoft (classic) stopped accepting new profiles on 2025-08-15; use front-door with a shared profile and endpoint instead.

### Features

* **distribution:** Azure Front Door distribution, remove Azure CDN classic ([#50](https://github.com/nullplatform/scopes-static-files/issues/50)) ([31a81bf](https://github.com/nullplatform/scopes-static-files/commit/31a81bf4f72dee24ad48ddfbc38c19b650f21c72))
* run with the credentials you already have — STATIC_FILES_ASSUME_ROLE_ARN=none ([795170f](https://github.com/nullplatform/scopes-static-files/commit/795170f2d220b4df3a849e40eee68d35cf4d68ab))

## [1.1.5](https://github.com/nullplatform/scopes-static-files/compare/v1.1.4...v1.1.5) (2026-09-21)


### Bug Fixes

* **deployment:** resolve scope-configuration by the scope's own dimensions ([#47](https://github.com/nullplatform/scopes-static-files/issues/47)) ([0f15714](https://github.com/nullplatform/scopes-static-files/commit/0f15714eada1a9e5061a23449fe7c27ac5ba07c6))

## [1.1.4](https://github.com/nullplatform/scopes-static-files/compare/v1.1.3...v1.1.4) (2026-09-18)


### Bug Fixes

* **requirements:** the policy data sources also need Get, not just List ([#42](https://github.com/nullplatform/scopes-static-files/issues/42)) ([e06bd37](https://github.com/nullplatform/scopes-static-files/commit/e06bd376d03bf5941ff6c9c81de58e15cb4e7283))

## [1.1.3](https://github.com/nullplatform/scopes-static-files/compare/v1.1.2...v1.1.3) (2026-09-18)


### Bug Fixes

* **requirements:** grant the agent read access to CloudFront policies ([#40](https://github.com/nullplatform/scopes-static-files/issues/40)) ([61c260b](https://github.com/nullplatform/scopes-static-files/commit/61c260b3b2a73ecd784f3ab0877b8abedec291e0))

## [1.1.2](https://github.com/nullplatform/scopes-static-files/compare/v1.1.1...v1.1.2) (2026-09-18)


### Bug Fixes

* **docs:** the agent needs read access to CloudFront managed policies ([#38](https://github.com/nullplatform/scopes-static-files/issues/38)) ([4f56153](https://github.com/nullplatform/scopes-static-files/commit/4f56153ab96b3fb9886d81b7c6beefd0368be7cf))

## [1.1.1](https://github.com/nullplatform/scopes-static-files/compare/v1.1.0...v1.1.1) (2026-09-18)


### Bug Fixes

* **ci:** auto-merge the release PR from workflow_run; Dependabot commits as fix(deps) ([7ad9f2d](https://github.com/nullplatform/scopes-static-files/commit/7ad9f2d9fe3402bceef6ee39eb916f99bfa11a5f))
* **ci:** merge the release PR from workflow_run instead of the gated pull_request trigger ([d113c24](https://github.com/nullplatform/scopes-static-files/commit/d113c2425ecfdda9f75c77ff0014d83a3e24022b))
* **deps:** dependabot commits as fix(deps) so the base image bump gets released ([0d2ccd2](https://github.com/nullplatform/scopes-static-files/commit/0d2ccd2a8179ec242c977a9b38a07f2c950c0a15))

## [1.1.0](https://github.com/nullplatform/scopes-static-files/compare/v1.0.0...v1.1.0) (2026-09-17)


### Features

* configurable cache mode and response headers policy per behavior ([#34](https://github.com/nullplatform/scopes-static-files/issues/34)) ([b359498](https://github.com/nullplatform/scopes-static-files/commit/b3594981290321f3f23418f9e9e28f0cdc17c81a))
* dependabot for base image bumps ([b563b08](https://github.com/nullplatform/scopes-static-files/commit/b563b086dd67e85cd8676132146fcf8445ca91ff))
* dependabot for base image bumps ([86a22d9](https://github.com/nullplatform/scopes-static-files/commit/86a22d9675aef01784559318304152ad8ad4ec4c))

## [1.0.0](https://github.com/nullplatform/scopes-static-files/compare/v0.5.0...v1.0.0) (2026-09-14)


### ⚠ BREAKING CHANGES

* distribution.lambda_associations is gone; attach functions through default_behavior or a behavior instead. The /static/* behavior and the SPA error responses are no longer created implicitly: declare them under behaviors and custom_error_responses.

### Features

* add Azure install reference for the static files scope ([632c34e](https://github.com/nullplatform/scopes-static-files/commit/632c34e105a998e3eda5a60c1b7351abb0ae69bc))
* configurable cache behaviors on the AWS distribution layer ([#28](https://github.com/nullplatform/scopes-static-files/issues/28)) ([ed5b2ce](https://github.com/nullplatform/scopes-static-files/commit/ed5b2ce1d99c4a431ed8bb326bc504905ea7fd73))
* **requirements/aws:** output CloudFront OAC bucket-policy statement ([d6e8157](https://github.com/nullplatform/scopes-static-files/commit/d6e8157b3ab7400eb7482196e9c35ce7f559948f))


### Bug Fixes

* declare the nullplatform provider source in the install example ([ed22cc1](https://github.com/nullplatform/scopes-static-files/commit/ed22cc19fc98f7b802eb9b8f406096abfb050ae8))
* **deps:** bump OpenTofu to 1.12.6 ([#29](https://github.com/nullplatform/scopes-static-files/issues/29)) ([c5630e4](https://github.com/nullplatform/scopes-static-files/commit/c5630e4e4a710135d711f14ba64d7898d4b5f0a7))
* **scripts:** generate the tofu test inside the module directory ([#27](https://github.com/nullplatform/scopes-static-files/issues/27)) ([ca4edd7](https://github.com/nullplatform/scopes-static-files/commit/ca4edd75784830d5c57b16eb1455d4cd25262c16))

## [0.5.0](https://github.com/nullplatform/scopes-static-files/compare/v0.4.0...v0.5.0) (2026-09-01)


### Features

* **ci:** build+push the worker image and register its artifact on release ([bbe9731](https://github.com/nullplatform/scopes-static-files/commit/bbe973113d7ba54de6d47eaba5e2bb5a5c58b34d))
* **ci:** build+push the worker image and register its artifact on release ([868eda8](https://github.com/nullplatform/scopes-static-files/commit/868eda8ada4b0e09051524535958f85a4dcad224))

## [0.4.0](https://github.com/nullplatform/scopes-static-files/compare/v0.3.0...v0.4.0) (2026-08-03)


### Features

* declare the scope's available actions in its spec ([#21](https://github.com/nullplatform/scopes-static-files/issues/21)) ([926bfdc](https://github.com/nullplatform/scopes-static-files/commit/926bfdc4fbd421e9714014a981eb9f3cebe816fd))

## [0.3.0](https://github.com/nullplatform/scopes-static-files/compare/v0.2.0...v0.3.0) (2026-07-06)


### Features

* add aws requirements module for static scope IAM and S3 resources ([535a7a7](https://github.com/nullplatform/scopes-static-files/commit/535a7a7064b2679ce44e8449b2089890c1a9b198))
* assume-role support for the static-files scope + requirements module ([59fee78](https://github.com/nullplatform/scopes-static-files/commit/59fee787dd390ea55a6c3b56d08a0e3598f1eb1a))
* assume-role support for the static-files scope + requirements module ([c8c83a4](https://github.com/nullplatform/scopes-static-files/commit/c8c83a4dd5a3358783f2fbc7d9b3880871e1d6b6))
* Lambda@Edge function associations for CloudFront distribution ([#12](https://github.com/nullplatform/scopes-static-files/issues/12)) ([cde9811](https://github.com/nullplatform/scopes-static-files/commit/cde98110e589fd0df15ab8ff7a8e80a9e62d39ba))
* replace requirements/aws module with manifest.json.tpl ([c0b7c75](https://github.com/nullplatform/scopes-static-files/commit/c0b7c751aafc3941f593c0847980de844a93810f))
* replace requirements/aws tf files with manifest.json ([e89559d](https://github.com/nullplatform/scopes-static-files/commit/e89559d7c340365d86cfe6aaaa1754d6a0c35782))
* **requirements:** add IAM role with parameterized variables ([efcb82e](https://github.com/nullplatform/scopes-static-files/commit/efcb82e5d57c046df03ba286b762c3402754f373))
* **requirements:** add S3 bucket policy enforcing HTTPS-only access ([4d84118](https://github.com/nullplatform/scopes-static-files/commit/4d84118c2c2f613cc99328efebef585c2457a96a))
* **requirements:** add S3 bucket with read and write policies ([a8bcd69](https://github.com/nullplatform/scopes-static-files/commit/a8bcd69b6ef071bba9e446dc626bb6ce41b488d2))
* restore requirements/aws as a tofu module ([3fe9a5c](https://github.com/nullplatform/scopes-static-files/commit/3fe9a5c20b7b14482c5a1bfb19bc3b09a09f7a1b))
* update manifest to Cloud Control API schema ([dcd46c2](https://github.com/nullplatform/scopes-static-files/commit/dcd46c283d91736b43a8ef1d9851ac42c9c9ae74))
* update manifest to typed resource lists schema ([670a447](https://github.com/nullplatform/scopes-static-files/commit/670a447f63f5fc7abfadf706a6bdcb9cb6c24dcb))
* update manifest to typed resources with policies array ([5876043](https://github.com/nullplatform/scopes-static-files/commit/5876043c9c7a00383a39c9dc251fa0efcb3b17d3))


### Bug Fixes

* hide WAF WebACL Name on non-AWS even when aws_security stays 'waf' ([#11](https://github.com/nullplatform/scopes-static-files/issues/11)) ([18a07db](https://github.com/nullplatform/scopes-static-files/commit/18a07dbf98a12e644f10317a6386fb0bcf6e8780))
