# Master physical data dictionary

PostgreSQL revision `0023_customer_profile_details`. The catalog was inspected on the disposable integration database. Every table below matches a registered SQLAlchemy model. The Alembic bookkeeping table is excluded.

Classifications indicate application sensitivity. Retention durations require operator review. Financial records, stock movements, evidence and delivery proof stay protected according to their table triggers. The project has no automatic deletion policy for those records. Credentials and active OTPs follow the expiry rules in the security specification.

See the [master ERD](master-erd.md) for cross-domain relationships.

## Identity, platform and audit

### `audit_events`

Audit events. Owned by `audit`. Related migrations `0004`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `occurred_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |
| `action` | `VARCHAR(64)` | no | ? | ? | Internal |
| `outcome` | `VARCHAR(8)` | no | ? | ? | Internal |
| `target_type` | `VARCHAR(32)` | no | ? | ? | Internal |
| `target_id` | `UUID` | no | ? | ? | Internal |
| `actor_user_id` | `UUID` | yes | ? | FK | Internal |
| `store_id` | `UUID` | yes | ? | FK | Internal |
| `request_id` | `UUID` | no | ? | ? | Internal |
| `facts` | `JSONB` | no | `'{}'::jsonb` | ? | Internal |

- Constraint `ck_audit_events_outcome` uses `CHECK (((outcome)::text = ANY ((ARRAY['SUCCESS'::character varying, 'DENIED'::character varying])::text[])))`.
- Constraint `audit_events_actor_user_id_fkey` uses `FOREIGN KEY (actor_user_id) REFERENCES users(id)`.
- Constraint `audit_events_store_id_fkey` uses `FOREIGN KEY (store_id) REFERENCES stores(id)`.
- Constraint `audit_events_pkey` uses `PRIMARY KEY (id)`.
- Index `audit_events_pkey` uses `CREATE UNIQUE INDEX audit_events_pkey ON public.audit_events USING btree (id)`.
- Index `ix_audit_events_request_id` uses `CREATE INDEX ix_audit_events_request_id ON public.audit_events USING btree (request_id)`.
- Index `ix_audit_events_target` uses `CREATE INDEX ix_audit_events_target ON public.audit_events USING btree (target_type, target_id, occurred_at)`.
- Mutability guard `CREATE TRIGGER audit_events_append_only BEFORE DELETE OR UPDATE OR TRUNCATE ON audit_events FOR EACH STATEMENT EXECUTE FUNCTION reject_audit_event_changes()`.

### `auth_sessions`

Auth sessions. Owned by `identity`. Related migrations `0003`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `user_id` | `UUID` | no | ? | FK | Internal |
| `access_token_hash` | `VARCHAR(64)` | no | ? | ? | Credential verifier or secret |
| `created_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |
| `access_expires_at` | `TIMESTAMP WITH TIME ZONE` | no | ? | ? | Internal |
| `expires_at` | `TIMESTAMP WITH TIME ZONE` | no | ? | ? | Internal |
| `revoked_at` | `TIMESTAMP WITH TIME ZONE` | yes | ? | ? | Internal |
| `mfa_verified_at` | `TIMESTAMP WITH TIME ZONE` | yes | ? | ? | Internal |

- Constraint `ck_auth_sessions_access_expiry` uses `CHECK ((access_expires_at <= expires_at))`.
- Constraint `auth_sessions_user_id_fkey` uses `FOREIGN KEY (user_id) REFERENCES users(id)`.
- Constraint `auth_sessions_pkey` uses `PRIMARY KEY (id)`.
- Constraint `auth_sessions_access_token_hash_key` uses `UNIQUE (access_token_hash)`.
- Index `auth_sessions_access_token_hash_key` uses `CREATE UNIQUE INDEX auth_sessions_access_token_hash_key ON public.auth_sessions USING btree (access_token_hash)`.
- Index `auth_sessions_pkey` uses `CREATE UNIQUE INDEX auth_sessions_pkey ON public.auth_sessions USING btree (id)`.
- Index `ix_auth_sessions_user_id` uses `CREATE INDEX ix_auth_sessions_user_id ON public.auth_sessions USING btree (user_id)`.

### `customer_addresses`

Customer addresses. Owned by `identity`. Related migrations `0011`, `0012`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `customer_id` | `UUID` | no | ? | FK | Internal |
| `label` | `VARCHAR(40)` | no | ? | ? | Internal |
| `recipient_name` | `VARCHAR(120)` | no | ? | ? | Personal or restricted operational data |
| `contact_phone` | `VARCHAR(16)` | no | ? | ? | Personal or restricted operational data |
| `building` | `VARCHAR(160)` | no | ? | ? | Internal |
| `street` | `VARCHAR(160)` | no | ? | ? | Internal |
| `locality` | `VARCHAR(120)` | no | ? | ? | Internal |
| `landmark` | `VARCHAR(160)` | yes | ? | ? | Internal |
| `city` | `VARCHAR(100)` | no | ? | ? | Internal |
| `state` | `VARCHAR(100)` | no | ? | ? | Internal |
| `postal_code` | `VARCHAR(6)` | no | ? | ? | Internal |
| `country_code` | `VARCHAR(2)` | no | `'IN'::character varying` | ? | Internal |
| `latitude` | `NUMERIC(9, 6)` | yes | ? | ? | Internal |
| `longitude` | `NUMERIC(9, 6)` | yes | ? | ? | Internal |
| `delivery_instructions` | `VARCHAR(500)` | yes | ? | ? | Internal |
| `is_default` | `BOOLEAN` | no | `false` | ? | Internal |
| `revision` | `INTEGER` | no | `1` | ? | Internal |
| `created_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |
| `updated_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |
| `archived_at` | `TIMESTAMP WITH TIME ZONE` | yes | ? | ? | Internal |

- Constraint `ck_address_coordinates` uses `CHECK ((((latitude IS NULL) AND (longitude IS NULL)) OR ((latitude IS NOT NULL) AND (longitude IS NOT NULL) AND ((latitude >= ('-90'::integer)::numeric) AND (latitude <= (90)::numeric)) AND ((longitude >= ('-180'::integer)::numeric) AND (longitude <= (180)::numeric)))))`.
- Constraint `ck_address_country` uses `CHECK (((country_code)::text = 'IN'::text))`.
- Constraint `ck_address_phone` uses `CHECK (((contact_phone)::text ~ '^[+][1-9][0-9]{7,14}$'::text))`.
- Constraint `ck_address_postal_code` uses `CHECK (((postal_code)::text ~ '^[1-9][0-9]{5}$'::text))`.
- Constraint `ck_address_revision_state` uses `CHECK (((revision > 0) AND ((archived_at IS NULL) OR (NOT is_default))))`.
- Constraint `customer_addresses_customer_id_fkey` uses `FOREIGN KEY (customer_id) REFERENCES customer_profiles(user_id)`.
- Constraint `customer_addresses_pkey` uses `PRIMARY KEY (id)`.
- Constraint `uq_customer_address_owner` uses `UNIQUE (id, customer_id)`.
- Index `customer_addresses_pkey` uses `CREATE UNIQUE INDEX customer_addresses_pkey ON public.customer_addresses USING btree (id)`.
- Index `ix_customer_addresses_owner` uses `CREATE INDEX ix_customer_addresses_owner ON public.customer_addresses USING btree (customer_id, id)`.
- Index `uq_customer_address_active_default` uses `CREATE UNIQUE INDEX uq_customer_address_active_default ON public.customer_addresses USING btree (customer_id) WHERE (is_default AND (archived_at IS NULL))`.
- Index `uq_customer_address_owner` uses `CREATE UNIQUE INDEX uq_customer_address_owner ON public.customer_addresses USING btree (id, customer_id)`.

### `customer_otp_challenges`

Customer otp challenges. Owned by `identity`. Related migrations `0007`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `phone_e164` | `VARCHAR(16)` | no | ? | ? | Personal or restricted operational data |
| `code_digest` | `VARCHAR(64)` | no | ? | ? | Credential verifier or secret |
| `created_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |
| `expires_at` | `TIMESTAMP WITH TIME ZONE` | no | ? | ? | Internal |
| `sent_at` | `TIMESTAMP WITH TIME ZONE` | yes | ? | ? | Internal |
| `consumed_at` | `TIMESTAMP WITH TIME ZONE` | yes | ? | ? | Internal |
| `superseded_at` | `TIMESTAMP WITH TIME ZONE` | yes | ? | ? | Internal |
| `failed_attempts` | `INTEGER` | no | `0` | ? | Internal |

- Constraint `ck_customer_otp_attempts` uses `CHECK (((failed_attempts >= 0) AND (failed_attempts <= 5)))`.
- Constraint `customer_otp_challenges_pkey` uses `PRIMARY KEY (id)`.
- Index `customer_otp_challenges_pkey` uses `CREATE UNIQUE INDEX customer_otp_challenges_pkey ON public.customer_otp_challenges USING btree (id)`.
- Index `uq_customer_otp_open_phone` uses `CREATE UNIQUE INDEX uq_customer_otp_open_phone ON public.customer_otp_challenges USING btree (phone_e164) WHERE ((superseded_at IS NULL) AND (consumed_at IS NULL))`.

### `customer_profiles`

Customer profiles. Owned by `identity`. Related migrations `0007`, `0023`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `user_id` | `UUID` | no | ? | PK, FK | Internal |
| `account_type` | `VARCHAR(8)` | no | `'CUSTOMER'::character varying` | FK | Internal |
| `phone_e164` | `VARCHAR(16)` | no | ? | ? | Personal or restricted operational data |
| `phone_verified_at` | `TIMESTAMP WITH TIME ZONE` | no | ? | ? | Personal or restricted operational data |
| `display_name` | `VARCHAR(120)` | yes | ? | ? | Personal data |
| `revision` | `INTEGER` | no | `1` | ? | Internal |

- Constraint `ck_customer_profile_revision` uses `CHECK (revision > 0)`.
- Constraint `ck_customer_profiles_account_type` uses `CHECK (((account_type)::text = 'CUSTOMER'::text))`.
- Constraint `customer_profiles_user_id_account_type_fkey` uses `FOREIGN KEY (user_id, account_type) REFERENCES users(id, account_type)`.
- Constraint `customer_profiles_pkey` uses `PRIMARY KEY (user_id)`.
- Constraint `customer_profiles_phone_e164_key` uses `UNIQUE (phone_e164)`.
- Index `customer_profiles_phone_e164_key` uses `CREATE UNIQUE INDEX customer_profiles_phone_e164_key ON public.customer_profiles USING btree (phone_e164)`.
- Index `customer_profiles_pkey` uses `CREATE UNIQUE INDEX customer_profiles_pkey ON public.customer_profiles USING btree (user_id)`.

### `legal_entities`

Legal entities. Owned by `platform`. Related migrations `0001`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `code` | `VARCHAR(32)` | no | ? | ? | Internal |
| `legal_name` | `VARCHAR(200)` | no | ? | ? | Internal |
| `is_active` | `BOOLEAN` | no | `true` | ? | Internal |

- Constraint `legal_entities_pkey` uses `PRIMARY KEY (id)`.
- Constraint `legal_entities_code_key` uses `UNIQUE (code)`.
- Index `legal_entities_code_key` uses `CREATE UNIQUE INDEX legal_entities_code_key ON public.legal_entities USING btree (code)`.
- Index `legal_entities_pkey` uses `CREATE UNIQUE INDEX legal_entities_pkey ON public.legal_entities USING btree (id)`.

### `mfa_credentials`

Mfa credentials. Owned by `identity`. Related migrations `0003`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `staff_id` | `UUID` | no | ? | PK, FK | Internal |
| `encrypted_secret` | `BYTEA` | no | ? | ? | Credential verifier or secret |
| `verified_at` | `TIMESTAMP WITH TIME ZONE` | yes | ? | ? | Internal |
| `last_time_step` | `INTEGER` | yes | ? | ? | Internal |

- Constraint `ck_mfa_credentials_verified` uses `CHECK (((verified_at IS NULL) = (last_time_step IS NULL)))`.
- Constraint `mfa_credentials_staff_id_fkey` uses `FOREIGN KEY (staff_id) REFERENCES staff_profiles(user_id)`.
- Constraint `mfa_credentials_pkey` uses `PRIMARY KEY (staff_id)`.
- Index `mfa_credentials_pkey` uses `CREATE UNIQUE INDEX mfa_credentials_pkey ON public.mfa_credentials USING btree (staff_id)`.

### `permissions`

Permissions. Owned by `identity`. Related migrations `0002`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `code` | `VARCHAR(64)` | no | ? | PK | Internal |
| `scope` | `VARCHAR(16)` | no | ? | ? | Internal |

- Constraint `ck_permissions_scope` uses `CHECK (((scope)::text = ANY ((ARRAY['GLOBAL'::character varying, 'STORE'::character varying, 'OWNER'::character varying, 'STORE_ASSIGNEE'::character varying])::text[])))`.
- Constraint `permissions_pkey` uses `PRIMARY KEY (code)`.
- Index `permissions_pkey` uses `CREATE UNIQUE INDEX permissions_pkey ON public.permissions USING btree (code)`.

### `refresh_tokens`

Refresh tokens. Owned by `identity`. Related migrations `0003`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `token_hash` | `VARCHAR(64)` | no | ? | PK | Credential verifier or secret |
| `session_id` | `UUID` | no | ? | FK | Internal |
| `issued_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |
| `used_at` | `TIMESTAMP WITH TIME ZONE` | yes | ? | ? | Internal |

- Constraint `refresh_tokens_session_id_fkey` uses `FOREIGN KEY (session_id) REFERENCES auth_sessions(id)`.
- Constraint `refresh_tokens_pkey` uses `PRIMARY KEY (token_hash)`.
- Index `ix_refresh_tokens_session_id` uses `CREATE INDEX ix_refresh_tokens_session_id ON public.refresh_tokens USING btree (session_id)`.
- Index `refresh_tokens_pkey` uses `CREATE UNIQUE INDEX refresh_tokens_pkey ON public.refresh_tokens USING btree (token_hash)`.

### `role_permissions`

Role permissions. Owned by `identity`. Related migrations `0002`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `role_code` | `VARCHAR(32)` | no | ? | PK, FK | Internal |
| `permission_code` | `VARCHAR(64)` | no | ? | PK, FK | Internal |

- Constraint `role_permissions_permission_code_fkey` uses `FOREIGN KEY (permission_code) REFERENCES permissions(code)`.
- Constraint `role_permissions_role_code_fkey` uses `FOREIGN KEY (role_code) REFERENCES roles(code)`.
- Constraint `role_permissions_pkey` uses `PRIMARY KEY (role_code, permission_code)`.
- Index `role_permissions_pkey` uses `CREATE UNIQUE INDEX role_permissions_pkey ON public.role_permissions USING btree (role_code, permission_code)`.

### `roles`

Roles. Owned by `identity`. Related migrations `0002`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `code` | `VARCHAR(32)` | no | ? | PK | Internal |
| `name` | `VARCHAR(80)` | no | ? | ? | Internal |
| `requires_mfa` | `BOOLEAN` | no | ? | ? | Internal |

- Constraint `roles_pkey` uses `PRIMARY KEY (code)`.
- Index `roles_pkey` uses `CREATE UNIQUE INDEX roles_pkey ON public.roles USING btree (code)`.

### `service_area_postal_codes`

Service area postal codes. Owned by `platform`. Related migrations `0001`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `service_area_id` | `UUID` | no | ? | PK, FK | Internal |
| `postal_code` | `VARCHAR(6)` | no | ? | PK | Internal |

- Constraint `ck_service_area_postal_code` uses `CHECK (((postal_code)::text ~ '^[1-9][0-9]{5}$'::text))`.
- Constraint `service_area_postal_codes_service_area_id_fkey` uses `FOREIGN KEY (service_area_id) REFERENCES service_areas(id)`.
- Constraint `service_area_postal_codes_pkey` uses `PRIMARY KEY (service_area_id, postal_code)`.
- Index `ix_service_area_postal_codes_lookup` uses `CREATE INDEX ix_service_area_postal_codes_lookup ON public.service_area_postal_codes USING btree (postal_code, service_area_id)`.
- Index `service_area_postal_codes_pkey` uses `CREATE UNIQUE INDEX service_area_postal_codes_pkey ON public.service_area_postal_codes USING btree (service_area_id, postal_code)`.

### `service_areas`

Service areas. Owned by `platform`. Related migrations `0001`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `code` | `VARCHAR(32)` | no | ? | ? | Internal |
| `name` | `VARCHAR(200)` | no | ? | ? | Internal |
| `is_active` | `BOOLEAN` | no | `true` | ? | Internal |

- Constraint `service_areas_pkey` uses `PRIMARY KEY (id)`.
- Constraint `service_areas_code_key` uses `UNIQUE (code)`.
- Index `service_areas_code_key` uses `CREATE UNIQUE INDEX service_areas_code_key ON public.service_areas USING btree (code)`.
- Index `service_areas_pkey` uses `CREATE UNIQUE INDEX service_areas_pkey ON public.service_areas USING btree (id)`.

### `staff_credentials`

Staff credentials. Owned by `identity`. Related migrations `0003`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `staff_id` | `UUID` | no | ? | PK, FK | Internal |
| `password_hash` | `VARCHAR(255)` | no | ? | ? | Credential verifier or secret |
| `changed_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |

- Constraint `staff_credentials_staff_id_fkey` uses `FOREIGN KEY (staff_id) REFERENCES staff_profiles(user_id)`.
- Constraint `staff_credentials_pkey` uses `PRIMARY KEY (staff_id)`.
- Index `staff_credentials_pkey` uses `CREATE UNIQUE INDEX staff_credentials_pkey ON public.staff_credentials USING btree (staff_id)`.

### `staff_profiles`

Staff profiles. Owned by `identity`. Related migrations `0003`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `user_id` | `UUID` | no | ? | PK, FK | Internal |
| `account_type` | `VARCHAR(8)` | no | `'STAFF'::character varying` | FK | Internal |
| `employee_code` | `VARCHAR(64)` | no | ? | ? | Internal |
| `login_name` | `VARCHAR(64)` | no | ? | ? | Personal or restricted operational data |
| `display_name` | `VARCHAR(120)` | no | ? | ? | Internal |

- Constraint `ck_staff_profiles_account_type` uses `CHECK (((account_type)::text = 'STAFF'::text))`.
- Constraint `ck_staff_profiles_login_name` uses `CHECK (((login_name)::text ~ '^[a-z0-9][a-z0-9._-]{2,63}$'::text))`.
- Constraint `staff_profiles_user_id_account_type_fkey` uses `FOREIGN KEY (user_id, account_type) REFERENCES users(id, account_type)`.
- Constraint `staff_profiles_pkey` uses `PRIMARY KEY (user_id)`.
- Constraint `staff_profiles_employee_code_key` uses `UNIQUE (employee_code)`.
- Constraint `staff_profiles_login_name_key` uses `UNIQUE (login_name)`.
- Index `staff_profiles_employee_code_key` uses `CREATE UNIQUE INDEX staff_profiles_employee_code_key ON public.staff_profiles USING btree (employee_code)`.
- Index `staff_profiles_login_name_key` uses `CREATE UNIQUE INDEX staff_profiles_login_name_key ON public.staff_profiles USING btree (login_name)`.
- Index `staff_profiles_pkey` uses `CREATE UNIQUE INDEX staff_profiles_pkey ON public.staff_profiles USING btree (user_id)`.

### `store_closures`

Store closures. Owned by `platform`. Related migrations `0011`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `store_id` | `UUID` | no | ? | FK | Internal |
| `starts_at` | `TIMESTAMP WITH TIME ZONE` | no | ? | ? | Internal |
| `ends_at` | `TIMESTAMP WITH TIME ZONE` | no | ? | ? | Internal |
| `reason` | `VARCHAR(500)` | no | ? | ? | Internal |
| `actor_id` | `UUID` | no | ? | FK | Internal |
| `revision` | `INTEGER` | no | `1` | ? | Internal |
| `created_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |
| `cancelled_at` | `TIMESTAMP WITH TIME ZONE` | yes | ? | ? | Internal |
| `cancelled_by` | `UUID` | yes | ? | FK | Internal |
| `cancellation_reason` | `VARCHAR(500)` | yes | ? | ? | Internal |

- Constraint `ck_store_closure_bounds` uses `CHECK ((starts_at < ends_at))`.
- Constraint `ck_store_closure_state` uses `CHECK ((((revision = 1) AND (cancelled_at IS NULL) AND (cancelled_by IS NULL) AND (cancellation_reason IS NULL)) OR ((revision = 2) AND (cancelled_at IS NOT NULL) AND (cancelled_by IS NOT NULL) AND (cancellation_reason IS NOT NULL))))`.
- Constraint `store_closures_actor_id_fkey` uses `FOREIGN KEY (actor_id) REFERENCES users(id)`.
- Constraint `store_closures_cancelled_by_fkey` uses `FOREIGN KEY (cancelled_by) REFERENCES users(id)`.
- Constraint `store_closures_store_id_fkey` uses `FOREIGN KEY (store_id) REFERENCES stores(id)`.
- Constraint `store_closures_pkey` uses `PRIMARY KEY (id)`.
- Index `ix_store_closure_period` uses `CREATE INDEX ix_store_closure_period ON public.store_closures USING btree (store_id, starts_at, ends_at)`.
- Index `store_closures_pkey` uses `CREATE UNIQUE INDEX store_closures_pkey ON public.store_closures USING btree (id)`.

### `store_operating_hours`

Store operating hours. Owned by `platform`. Related migrations `0011`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `schedule_id` | `UUID` | no | ? | PK, FK | Internal |
| `weekday` | `INTEGER` | no | ? | PK | Internal |
| `opens_minute` | `INTEGER` | no | ? | PK | Internal |
| `closes_minute` | `INTEGER` | no | ? | ? | Internal |

- Constraint `ck_operating_hours_bounds` uses `CHECK ((((weekday >= 0) AND (weekday <= 6)) AND (opens_minute >= 0) AND (opens_minute < closes_minute) AND (closes_minute <= 1440)))`.
- Constraint `store_operating_hours_schedule_id_fkey` uses `FOREIGN KEY (schedule_id) REFERENCES store_schedules(id)`.
- Constraint `store_operating_hours_pkey` uses `PRIMARY KEY (schedule_id, weekday, opens_minute)`.
- Constraint `ex_schedule_weekday_minutes` uses `EXCLUDE USING gist (schedule_id WITH =, weekday WITH =, int4range(opens_minute, closes_minute, '[)'::text) WITH &&)`.
- Index `ex_schedule_weekday_minutes` uses `CREATE INDEX ex_schedule_weekday_minutes ON public.store_operating_hours USING gist (schedule_id, weekday, int4range(opens_minute, closes_minute, '[)'::text))`.
- Index `store_operating_hours_pkey` uses `CREATE UNIQUE INDEX store_operating_hours_pkey ON public.store_operating_hours USING btree (schedule_id, weekday, opens_minute)`.
- Mutability guard `CREATE TRIGGER delivery_version_immutable BEFORE DELETE OR UPDATE OR TRUNCATE ON store_operating_hours FOR EACH STATEMENT EXECUTE FUNCTION reject_delivery_version_changes()`.

### `store_schedules`

Store schedules. Owned by `platform`. Related migrations `0011`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `store_id` | `UUID` | no | ? | FK | Internal |
| `effective_from` | `DATE` | no | ? | ? | Internal |
| `effective_to` | `DATE` | no | ? | ? | Internal |
| `revision` | `INTEGER` | no | ? | ? | Internal |
| `actor_id` | `UUID` | no | ? | FK | Internal |
| `reason` | `VARCHAR(500)` | no | ? | ? | Internal |
| `created_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |

- Constraint `ck_schedule_bounds` uses `CHECK (((effective_from < effective_to) AND (revision > 0)))`.
- Constraint `store_schedules_actor_id_fkey` uses `FOREIGN KEY (actor_id) REFERENCES users(id)`.
- Constraint `store_schedules_store_id_fkey` uses `FOREIGN KEY (store_id) REFERENCES stores(id)`.
- Constraint `store_schedules_pkey` uses `PRIMARY KEY (id)`.
- Constraint `uq_schedule_revision` uses `UNIQUE (store_id, revision)`.
- Constraint `ex_store_schedule_dates` uses `EXCLUDE USING gist (store_id WITH =, daterange(effective_from, effective_to, '[)'::text) WITH &&)`.
- Index `ex_store_schedule_dates` uses `CREATE INDEX ex_store_schedule_dates ON public.store_schedules USING gist (store_id, daterange(effective_from, effective_to, '[)'::text))`.
- Index `store_schedules_pkey` uses `CREATE UNIQUE INDEX store_schedules_pkey ON public.store_schedules USING btree (id)`.
- Index `uq_schedule_revision` uses `CREATE UNIQUE INDEX uq_schedule_revision ON public.store_schedules USING btree (store_id, revision)`.
- Mutability guard `CREATE TRIGGER delivery_version_immutable BEFORE DELETE OR UPDATE OR TRUNCATE ON store_schedules FOR EACH STATEMENT EXECUTE FUNCTION reject_delivery_version_changes()`.

### `store_service_areas`

Store service areas. Owned by `platform`. Related migrations `0001`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `store_id` | `UUID` | no | ? | PK, FK | Internal |
| `service_area_id` | `UUID` | no | ? | PK, FK | Internal |
| `priority` | `INTEGER` | no | `0` | ? | Internal |
| `is_active` | `BOOLEAN` | no | `true` | ? | Internal |

- Constraint `ck_store_service_area_priority` uses `CHECK ((priority >= 0))`.
- Constraint `store_service_areas_service_area_id_fkey` uses `FOREIGN KEY (service_area_id) REFERENCES service_areas(id)`.
- Constraint `store_service_areas_store_id_fkey` uses `FOREIGN KEY (store_id) REFERENCES stores(id)`.
- Constraint `store_service_areas_pkey` uses `PRIMARY KEY (store_id, service_area_id)`.
- Index `ix_store_service_areas_service_area_id` uses `CREATE INDEX ix_store_service_areas_service_area_id ON public.store_service_areas USING btree (service_area_id)`.
- Index `store_service_areas_pkey` uses `CREATE UNIQUE INDEX store_service_areas_pkey ON public.store_service_areas USING btree (store_id, service_area_id)`.

### `stores`

Stores. Owned by `platform`. Related migrations `0001`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `legal_entity_id` | `UUID` | no | ? | FK | Internal |
| `code` | `VARCHAR(32)` | no | ? | ? | Internal |
| `name` | `VARCHAR(200)` | no | ? | ? | Internal |
| `timezone` | `VARCHAR(64)` | no | `'Asia/Kolkata'::character varying` | ? | Internal |
| `is_active` | `BOOLEAN` | no | `true` | ? | Internal |

- Constraint `stores_legal_entity_id_fkey` uses `FOREIGN KEY (legal_entity_id) REFERENCES legal_entities(id)`.
- Constraint `stores_pkey` uses `PRIMARY KEY (id)`.
- Constraint `stores_code_key` uses `UNIQUE (code)`.
- Index `ix_stores_legal_entity_id` uses `CREATE INDEX ix_stores_legal_entity_id ON public.stores USING btree (legal_entity_id)`.
- Index `stores_code_key` uses `CREATE UNIQUE INDEX stores_code_key ON public.stores USING btree (code)`.
- Index `stores_pkey` uses `CREATE UNIQUE INDEX stores_pkey ON public.stores USING btree (id)`.

### `user_roles`

User roles. Owned by `identity`. Related migrations `0002`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `user_id` | `UUID` | no | ? | FK | Internal |
| `account_type` | `VARCHAR(8)` | no | ? | FK | Internal |
| `role_code` | `VARCHAR(32)` | no | ? | FK | Internal |
| `store_id` | `UUID` | yes | ? | FK | Internal |
| `request_id` | `UUID` | no | ? | ? | Internal |
| `granted_by_id` | `UUID` | yes | ? | FK | Internal |
| `granted_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |
| `revoked_by_id` | `UUID` | yes | ? | FK | Internal |
| `revoked_at` | `TIMESTAMP WITH TIME ZONE` | yes | ? | ? | Internal |

- Constraint `ck_user_roles_revoke` uses `CHECK (((revoked_by_id IS NULL) OR (revoked_at IS NOT NULL)))`.
- Constraint `ck_user_roles_scope` uses `CHECK (((((account_type)::text = 'CUSTOMER'::text) AND ((role_code)::text = 'CUSTOMER'::text) AND (store_id IS NULL)) OR (((account_type)::text = 'STAFF'::text) AND ((role_code)::text = 'SUPER_ADMIN'::text) AND (store_id IS NULL)) OR (((account_type)::text = 'STAFF'::text) AND ((role_code)::text <> ALL ((ARRAY['CUSTOMER'::character varying, 'SUPER_ADMIN'::character varying])::text[])) AND (store_id IS NOT NULL))))`.
- Constraint `user_roles_granted_by_id_fkey` uses `FOREIGN KEY (granted_by_id) REFERENCES users(id)`.
- Constraint `user_roles_revoked_by_id_fkey` uses `FOREIGN KEY (revoked_by_id) REFERENCES users(id)`.
- Constraint `user_roles_role_code_fkey` uses `FOREIGN KEY (role_code) REFERENCES roles(code)`.
- Constraint `user_roles_store_id_fkey` uses `FOREIGN KEY (store_id) REFERENCES stores(id)`.
- Constraint `user_roles_user_id_account_type_fkey` uses `FOREIGN KEY (user_id, account_type) REFERENCES users(id, account_type)`.
- Constraint `user_roles_pkey` uses `PRIMARY KEY (id)`.
- Constraint `uq_user_roles_request` uses `UNIQUE (user_id, request_id)`.
- Index `ix_user_roles_store_id` uses `CREATE INDEX ix_user_roles_store_id ON public.user_roles USING btree (store_id)`.
- Index `uq_user_roles_active_global` uses `CREATE UNIQUE INDEX uq_user_roles_active_global ON public.user_roles USING btree (user_id) WHERE ((revoked_at IS NULL) AND (store_id IS NULL))`.
- Index `uq_user_roles_active_store` uses `CREATE UNIQUE INDEX uq_user_roles_active_store ON public.user_roles USING btree (user_id, store_id) WHERE ((revoked_at IS NULL) AND (store_id IS NOT NULL))`.
- Index `uq_user_roles_request` uses `CREATE UNIQUE INDEX uq_user_roles_request ON public.user_roles USING btree (user_id, request_id)`.
- Index `user_roles_pkey` uses `CREATE UNIQUE INDEX user_roles_pkey ON public.user_roles USING btree (id)`.

### `users`

Users. Owned by `identity`. Related migrations `0002`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `account_type` | `VARCHAR(8)` | no | ? | ? | Internal |
| `status` | `VARCHAR(12)` | no | `'ACTIVE'::character varying` | ? | Internal |
| `created_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |

- Constraint `ck_users_account_type` uses `CHECK (((account_type)::text = ANY ((ARRAY['CUSTOMER'::character varying, 'STAFF'::character varying])::text[])))`.
- Constraint `ck_users_status` uses `CHECK (((status)::text = ANY ((ARRAY['ACTIVE'::character varying, 'SUSPENDED'::character varying, 'DISABLED'::character varying])::text[])))`.
- Constraint `users_pkey` uses `PRIMARY KEY (id)`.
- Constraint `uq_users_id_account_type` uses `UNIQUE (id, account_type)`.
- Index `uq_users_id_account_type` uses `CREATE UNIQUE INDEX uq_users_id_account_type ON public.users USING btree (id, account_type)`.
- Index `users_pkey` uses `CREATE UNIQUE INDEX users_pkey ON public.users USING btree (id)`.

## Catalogue, ingestion, authenticity and tax

### `categories`

Categories. Owned by `catalogue`. Related migrations `0005`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `code` | `VARCHAR(32)` | no | ? | ? | Internal |
| `name` | `VARCHAR(120)` | no | ? | ? | Internal |
| `parent_id` | `UUID` | yes | ? | FK | Internal |
| `is_active` | `BOOLEAN` | no | `true` | ? | Internal |

- Constraint `categories_parent_id_fkey` uses `FOREIGN KEY (parent_id) REFERENCES categories(id)`.
- Constraint `categories_pkey` uses `PRIMARY KEY (id)`.
- Constraint `categories_code_key` uses `UNIQUE (code)`.
- Index `categories_code_key` uses `CREATE UNIQUE INDEX categories_code_key ON public.categories USING btree (code)`.
- Index `categories_pkey` uses `CREATE UNIQUE INDEX categories_pkey ON public.categories USING btree (id)`.
- Index `ix_categories_parent_id` uses `CREATE INDEX ix_categories_parent_id ON public.categories USING btree (parent_id)`.

### `category_publication_policies`

Category publication policies. Owned by `catalogue`. Related migrations `0008`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `category_id` | `UUID` | no | ? | PK, FK | Internal |
| `min_shelf_life_days` | `INTEGER` | no | ? | ? | Internal |
| `expiry_required` | `BOOLEAN` | no | ? | ? | Internal |
| `declarations` | `JSONB` | no | ? | ? | Internal |
| `revision` | `INTEGER` | no | `1` | ? | Internal |

- Constraint `ck_category_declaration_policy` uses `CHECK ((jsonb_typeof(declarations) = 'object'::text))`.
- Constraint `ck_category_min_shelf_life` uses `CHECK ((min_shelf_life_days >= 0))`.
- Constraint `ck_category_policy_revision` uses `CHECK ((revision > 0))`.
- Constraint `category_publication_policies_category_id_fkey` uses `FOREIGN KEY (category_id) REFERENCES categories(id)`.
- Constraint `category_publication_policies_pkey` uses `PRIMARY KEY (category_id)`.
- Index `category_publication_policies_pkey` uses `CREATE UNIQUE INDEX category_publication_policies_pkey ON public.category_publication_policies USING btree (category_id)`.

### `delivery_tax_profiles`

Delivery tax profiles. Owned by `taxation`. Related migrations `0011`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `classification_id` | `UUID` | no | ? | FK | Internal |
| `starts_at` | `TIMESTAMP WITH TIME ZONE` | no | ? | ? | Internal |
| `ends_at` | `TIMESTAMP WITH TIME ZONE` | no | ? | ? | Internal |
| `rate_basis_points` | `INTEGER` | no | ? | ? | Internal |
| `tax_inclusive` | `BOOLEAN` | no | ? | ? | Internal |
| `revision` | `INTEGER` | no | ? | ? | Internal |
| `actor_id` | `UUID` | no | ? | FK | Internal |
| `reason` | `VARCHAR(500)` | no | ? | ? | Internal |
| `created_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |

- Constraint `ck_delivery_tax_profile_bounds` uses `CHECK (((starts_at < ends_at) AND ((rate_basis_points >= 0) AND (rate_basis_points <= 10000)) AND (revision > 0)))`.
- Constraint `delivery_tax_profiles_actor_id_fkey` uses `FOREIGN KEY (actor_id) REFERENCES users(id)`.
- Constraint `delivery_tax_profiles_classification_id_fkey` uses `FOREIGN KEY (classification_id) REFERENCES tax_classifications(id)`.
- Constraint `delivery_tax_profiles_pkey` uses `PRIMARY KEY (id)`.
- Constraint `uq_delivery_tax_profile_revision` uses `UNIQUE (classification_id, revision)`.
- Constraint `ex_delivery_tax_profile_period` uses `EXCLUDE USING gist (classification_id WITH =, tstzrange(starts_at, ends_at, '[)'::text) WITH &&)`.
- Index `delivery_tax_profiles_pkey` uses `CREATE UNIQUE INDEX delivery_tax_profiles_pkey ON public.delivery_tax_profiles USING btree (id)`.
- Index `ex_delivery_tax_profile_period` uses `CREATE INDEX ex_delivery_tax_profile_period ON public.delivery_tax_profiles USING gist (classification_id, tstzrange(starts_at, ends_at, '[)'::text))`.
- Index `uq_delivery_tax_profile_revision` uses `CREATE UNIQUE INDEX uq_delivery_tax_profile_revision ON public.delivery_tax_profiles USING btree (classification_id, revision)`.
- Mutability guard `CREATE TRIGGER delivery_version_immutable BEFORE DELETE OR UPDATE OR TRUNCATE ON delivery_tax_profiles FOR EACH STATEMENT EXECUTE FUNCTION reject_delivery_version_changes()`.

### `evidence_bundle_items`

Evidence bundle items. Owned by `ingestion`. Related migrations `0008`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `bundle_id` | `UUID` | no | ? | PK, FK | Internal |
| `evidence_id` | `UUID` | no | ? | PK, FK | Internal |
| `store_id` | `UUID` | no | ? | FK | Internal |

- Constraint `evidence_bundle_items_bundle_id_store_id_fkey` uses `FOREIGN KEY (bundle_id, store_id) REFERENCES evidence_bundles(id, store_id)`.
- Constraint `evidence_bundle_items_evidence_id_store_id_fkey` uses `FOREIGN KEY (evidence_id, store_id) REFERENCES evidence_objects(id, store_id)`.
- Constraint `evidence_bundle_items_pkey` uses `PRIMARY KEY (bundle_id, evidence_id)`.
- Index `evidence_bundle_items_pkey` uses `CREATE UNIQUE INDEX evidence_bundle_items_pkey ON public.evidence_bundle_items USING btree (bundle_id, evidence_id)`.
- Mutability guard `CREATE TRIGGER publication_history_immutable BEFORE DELETE OR UPDATE OR TRUNCATE ON evidence_bundle_items FOR EACH STATEMENT EXECUTE FUNCTION reject_publication_history_changes()`.

### `evidence_bundles`

Evidence bundles. Owned by `ingestion`. Related migrations `0008`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `store_id` | `UUID` | no | ? | FK | Internal |

- Constraint `evidence_bundles_store_id_fkey` uses `FOREIGN KEY (store_id) REFERENCES stores(id)`.
- Constraint `evidence_bundles_pkey` uses `PRIMARY KEY (id)`.
- Constraint `uq_evidence_bundle_store` uses `UNIQUE (id, store_id)`.
- Index `evidence_bundles_pkey` uses `CREATE UNIQUE INDEX evidence_bundles_pkey ON public.evidence_bundles USING btree (id)`.
- Index `uq_evidence_bundle_store` uses `CREATE UNIQUE INDEX uq_evidence_bundle_store ON public.evidence_bundles USING btree (id, store_id)`.
- Mutability guard `CREATE TRIGGER publication_history_immutable BEFORE DELETE OR UPDATE OR TRUNCATE ON evidence_bundles FOR EACH STATEMENT EXECUTE FUNCTION reject_publication_history_changes()`.

### `evidence_objects`

Evidence objects. Owned by `ingestion`. Related migrations `0008`, `0009`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `store_id` | `UUID` | no | ? | FK | Internal |
| `uploaded_by` | `UUID` | no | ? | FK | Internal |
| `category` | `VARCHAR(24)` | no | ? | ? | Internal |
| `object_key` | `VARCHAR(256)` | no | ? | ? | Restricted provider or storage reference |
| `content_type` | `VARCHAR(64)` | no | ? | ? | Internal |
| `size_bytes` | `INTEGER` | no | ? | ? | Internal |
| `checksum_sha256` | `VARCHAR(64)` | no | ? | ? | Internal |
| `created_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |

- Constraint `ck_evidence_category` uses `CHECK (((category)::text = ANY ((ARRAY['LABEL'::character varying, 'PRODUCT_IMAGE'::character varying, 'PRODUCT'::character varying, 'LOT'::character varying, 'INVOICE'::character varying, 'FRONT'::character varying, 'BACK'::character varying, 'INGREDIENTS'::character varying, 'NUTRITION'::character varying, 'ALLERGEN'::character varying, 'REGULATORY'::character varying, 'BATCH_MANUFACTURE'::character varying, 'EXPIRY'::character varying, 'PRINTED_MRP'::character varying, 'PURCHASE'::character varying])::text[])))`.
- Constraint `ck_evidence_size` uses `CHECK ((size_bytes > 0))`.
- Constraint `evidence_objects_store_id_fkey` uses `FOREIGN KEY (store_id) REFERENCES stores(id)`.
- Constraint `evidence_objects_uploaded_by_fkey` uses `FOREIGN KEY (uploaded_by) REFERENCES users(id)`.
- Constraint `evidence_objects_pkey` uses `PRIMARY KEY (id)`.
- Constraint `evidence_objects_object_key_key` uses `UNIQUE (object_key)`.
- Constraint `uq_evidence_object_store` uses `UNIQUE (id, store_id)`.
- Index `evidence_objects_object_key_key` uses `CREATE UNIQUE INDEX evidence_objects_object_key_key ON public.evidence_objects USING btree (object_key)`.
- Index `evidence_objects_pkey` uses `CREATE UNIQUE INDEX evidence_objects_pkey ON public.evidence_objects USING btree (id)`.
- Index `ix_evidence_objects_store_id` uses `CREATE INDEX ix_evidence_objects_store_id ON public.evidence_objects USING btree (store_id)`.
- Index `uq_evidence_object_store` uses `CREATE UNIQUE INDEX uq_evidence_object_store ON public.evidence_objects USING btree (id, store_id)`.
- Mutability guard `CREATE TRIGGER publication_history_immutable BEFORE DELETE OR UPDATE OR TRUNCATE ON evidence_objects FOR EACH STATEMENT EXECUTE FUNCTION reject_publication_history_changes()`.

### `ingestion_barcode_lookups`

Ingestion barcode lookups. Owned by `ingestion`. Related migrations `0009`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `store_id` | `UUID` | no | ? | FK | Internal |
| `actor_id` | `UUID` | no | ? | FK | Internal |
| `scheme` | `VARCHAR(16)` | no | ? | ? | Internal |
| `normalized_barcode` | `VARCHAR(64)` | no | ? | ? | Internal |
| `results` | `JSONB` | no | ? | ? | Internal |
| `request_id` | `UUID` | no | ? | ? | Internal |
| `created_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |

- Constraint `ingestion_barcode_lookups_actor_id_fkey` uses `FOREIGN KEY (actor_id) REFERENCES users(id)`.
- Constraint `ingestion_barcode_lookups_store_id_fkey` uses `FOREIGN KEY (store_id) REFERENCES stores(id)`.
- Constraint `ingestion_barcode_lookups_pkey` uses `PRIMARY KEY (id)`.
- Constraint `uq_barcode_lookup_store` uses `UNIQUE (id, store_id)`.
- Index `ingestion_barcode_lookups_pkey` uses `CREATE UNIQUE INDEX ingestion_barcode_lookups_pkey ON public.ingestion_barcode_lookups USING btree (id)`.
- Index `ix_ingestion_barcode_lookups_store_id` uses `CREATE INDEX ix_ingestion_barcode_lookups_store_id ON public.ingestion_barcode_lookups USING btree (store_id)`.
- Index `uq_barcode_lookup_store` uses `CREATE UNIQUE INDEX uq_barcode_lookup_store ON public.ingestion_barcode_lookups USING btree (id, store_id)`.
- Mutability guard `CREATE TRIGGER ingestion_history_immutable BEFORE DELETE OR UPDATE OR TRUNCATE ON ingestion_barcode_lookups FOR EACH STATEMENT EXECUTE FUNCTION reject_ingestion_history_changes()`.

### `ingestion_confirmations`

Ingestion confirmations. Owned by `ingestion`. Related migrations `0009`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `draft_id` | `UUID` | no | ? | FK | Internal |
| `field` | `VARCHAR(40)` | no | ? | FK | Internal |
| `observation_id` | `UUID` | no | ? | FK | Internal |
| `evidence_id` | `UUID` | no | ? | FK | Internal |
| `actor_id` | `UUID` | no | ? | FK | Internal |
| `reason` | `VARCHAR(500)` | no | ? | ? | Internal |
| `revision` | `INTEGER` | no | ? | ? | Internal |
| `confirmed_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |

- Constraint `ingestion_confirmations_actor_id_fkey` uses `FOREIGN KEY (actor_id) REFERENCES users(id)`.
- Constraint `ingestion_confirmations_draft_id_evidence_id_fkey` uses `FOREIGN KEY (draft_id, evidence_id) REFERENCES ingestion_draft_evidence(draft_id, evidence_id)`.
- Constraint `ingestion_confirmations_observation_id_draft_id_field_fkey` uses `FOREIGN KEY (observation_id, draft_id, field) REFERENCES ingestion_observations(id, draft_id, field)`.
- Constraint `ingestion_confirmations_pkey` uses `PRIMARY KEY (id)`.
- Constraint `uq_ingestion_confirmation_revision` uses `UNIQUE (draft_id, field, revision)`.
- Index `ingestion_confirmations_pkey` uses `CREATE UNIQUE INDEX ingestion_confirmations_pkey ON public.ingestion_confirmations USING btree (id)`.
- Index `uq_ingestion_confirmation_revision` uses `CREATE UNIQUE INDEX uq_ingestion_confirmation_revision ON public.ingestion_confirmations USING btree (draft_id, field, revision)`.
- Mutability guard `CREATE TRIGGER ingestion_history_immutable BEFORE DELETE OR UPDATE OR TRUNCATE ON ingestion_confirmations FOR EACH STATEMENT EXECUTE FUNCTION reject_ingestion_history_changes()`.

### `ingestion_draft_evidence`

Ingestion draft evidence. Owned by `ingestion`. Related migrations `0009`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `draft_id` | `UUID` | no | ? | PK, FK | Internal |
| `evidence_id` | `UUID` | no | ? | PK, FK | Internal |
| `store_id` | `UUID` | no | ? | FK | Internal |
| `actor_id` | `UUID` | no | ? | FK | Internal |
| `attached_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |

- Constraint `ingestion_draft_evidence_actor_id_fkey` uses `FOREIGN KEY (actor_id) REFERENCES users(id)`.
- Constraint `ingestion_draft_evidence_draft_id_store_id_fkey` uses `FOREIGN KEY (draft_id, store_id) REFERENCES ingestion_drafts(id, store_id)`.
- Constraint `ingestion_draft_evidence_evidence_id_store_id_fkey` uses `FOREIGN KEY (evidence_id, store_id) REFERENCES evidence_objects(id, store_id)`.
- Constraint `ingestion_draft_evidence_pkey` uses `PRIMARY KEY (draft_id, evidence_id)`.
- Index `ingestion_draft_evidence_pkey` uses `CREATE UNIQUE INDEX ingestion_draft_evidence_pkey ON public.ingestion_draft_evidence USING btree (draft_id, evidence_id)`.
- Mutability guard `CREATE TRIGGER ingestion_history_immutable BEFORE DELETE OR UPDATE OR TRUNCATE ON ingestion_draft_evidence FOR EACH STATEMENT EXECUTE FUNCTION reject_ingestion_history_changes()`.

### `ingestion_drafts`

Ingestion drafts. Owned by `ingestion`. Related migrations `0009`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `store_id` | `UUID` | no | ? | FK | Internal |
| `created_by` | `UUID` | no | ? | FK | Internal |
| `client_draft_id` | `UUID` | no | ? | ? | Internal |
| `creation_fingerprint` | `VARCHAR(64)` | no | ? | ? | Internal |
| `scheme` | `VARCHAR(16)` | no | ? | ? | Internal |
| `normalized_barcode` | `VARCHAR(64)` | no | ? | ? | Internal |
| `lookup_id` | `UUID` | yes | ? | FK | Internal |
| `candidate_sku_id` | `UUID` | yes | ? | FK | Internal |
| `candidate_version_id` | `UUID` | yes | ? | FK | Internal |
| `supplier_id` | `UUID` | yes | ? | FK | Internal |
| `purchase_ref` | `VARCHAR(120)` | yes | ? | ? | Internal |
| `state` | `VARCHAR(16)` | no | `'CAPTURE'::character varying` | ? | Internal |
| `revision` | `INTEGER` | no | `1` | ? | Internal |
| `trust_tier` | `INTEGER` | no | `4` | ? | Internal |
| `trust_reasons` | `JSONB` | no | ? | ? | Internal |
| `submitted_sku_id` | `UUID` | yes | ? | FK | Internal |
| `submitted_version_id` | `UUID` | yes | ? | FK | Internal |
| `submitted_at` | `TIMESTAMP WITH TIME ZONE` | yes | ? | ? | Internal |
| `created_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |
| `updated_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |

- Constraint `ck_ingestion_candidate_scope` uses `CHECK (((candidate_version_id IS NULL) OR (candidate_sku_id IS NOT NULL)))`.
- Constraint `ck_ingestion_draft_counters` uses `CHECK (((revision > 0) AND ((trust_tier >= 1) AND (trust_tier <= 4))))`.
- Constraint `ck_ingestion_draft_state` uses `CHECK (((state)::text = ANY ((ARRAY['CAPTURE'::character varying, 'REVIEW'::character varying, 'CORRECTION'::character varying, 'SUBMITTED'::character varying, 'ABANDONED'::character varying])::text[])))`.
- Constraint `ck_ingestion_submission` uses `CHECK (((((state)::text = 'SUBMITTED'::text) AND (submitted_version_id IS NOT NULL) AND (submitted_sku_id IS NOT NULL) AND (submitted_at IS NOT NULL)) OR (((state)::text <> 'SUBMITTED'::text) AND (submitted_version_id IS NULL) AND (submitted_sku_id IS NULL) AND (submitted_at IS NULL))))`.
- Constraint `ingestion_drafts_candidate_sku_id_fkey` uses `FOREIGN KEY (candidate_sku_id) REFERENCES skus(id)`.
- Constraint `ingestion_drafts_candidate_version_id_candidate_sku_id_fkey` uses `FOREIGN KEY (candidate_version_id, candidate_sku_id) REFERENCES product_versions(id, sku_id)`.
- Constraint `ingestion_drafts_created_by_fkey` uses `FOREIGN KEY (created_by) REFERENCES users(id)`.
- Constraint `ingestion_drafts_lookup_id_store_id_fkey` uses `FOREIGN KEY (lookup_id, store_id) REFERENCES ingestion_barcode_lookups(id, store_id)`.
- Constraint `ingestion_drafts_store_id_fkey` uses `FOREIGN KEY (store_id) REFERENCES stores(id)`.
- Constraint `ingestion_drafts_submitted_version_id_submitted_sku_id_fkey` uses `FOREIGN KEY (submitted_version_id, submitted_sku_id) REFERENCES product_versions(id, sku_id)`.
- Constraint `ingestion_drafts_supplier_id_fkey` uses `FOREIGN KEY (supplier_id) REFERENCES suppliers(id)`.
- Constraint `ingestion_drafts_pkey` uses `PRIMARY KEY (id)`.
- Constraint `uq_ingestion_client_draft` uses `UNIQUE (store_id, client_draft_id)`.
- Constraint `uq_ingestion_draft_store` uses `UNIQUE (id, store_id)`.
- Index `ingestion_drafts_pkey` uses `CREATE UNIQUE INDEX ingestion_drafts_pkey ON public.ingestion_drafts USING btree (id)`.
- Index `ix_ingestion_draft_review` uses `CREATE INDEX ix_ingestion_draft_review ON public.ingestion_drafts USING btree (store_id, state, id)`.
- Index `uq_ingestion_client_draft` uses `CREATE UNIQUE INDEX uq_ingestion_client_draft ON public.ingestion_drafts USING btree (store_id, client_draft_id)`.
- Index `uq_ingestion_draft_store` uses `CREATE UNIQUE INDEX uq_ingestion_draft_store ON public.ingestion_drafts USING btree (id, store_id)`.

### `ingestion_extraction_runs`

Ingestion extraction runs. Owned by `ingestion`. Related migrations `0009`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `draft_id` | `UUID` | no | ? | FK | Internal |
| `evidence_id` | `UUID` | no | ? | FK | Internal |
| `request_id` | `UUID` | no | ? | ? | Internal |
| `actor_id` | `UUID` | no | ? | FK | Internal |
| `provider` | `VARCHAR(64)` | yes | ? | ? | Internal |
| `status` | `VARCHAR(16)` | no | ? | ? | Internal |
| `completed_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |

- Constraint `ck_ingestion_extraction_status` uses `CHECK (((status)::text = ANY ((ARRAY['SUCCEEDED'::character varying, 'DISABLED'::character varying, 'TIMEOUT'::character varying, 'FAILED'::character varying])::text[])))`.
- Constraint `ingestion_extraction_runs_actor_id_fkey` uses `FOREIGN KEY (actor_id) REFERENCES users(id)`.
- Constraint `ingestion_extraction_runs_draft_id_evidence_id_fkey` uses `FOREIGN KEY (draft_id, evidence_id) REFERENCES ingestion_draft_evidence(draft_id, evidence_id)`.
- Constraint `ingestion_extraction_runs_pkey` uses `PRIMARY KEY (id)`.
- Constraint `uq_ingestion_extraction_evidence` uses `UNIQUE (id, draft_id, evidence_id)`.
- Constraint `uq_ingestion_extraction_request` uses `UNIQUE (draft_id, request_id)`.
- Index `ingestion_extraction_runs_pkey` uses `CREATE UNIQUE INDEX ingestion_extraction_runs_pkey ON public.ingestion_extraction_runs USING btree (id)`.
- Index `uq_ingestion_extraction_evidence` uses `CREATE UNIQUE INDEX uq_ingestion_extraction_evidence ON public.ingestion_extraction_runs USING btree (id, draft_id, evidence_id)`.
- Index `uq_ingestion_extraction_request` uses `CREATE UNIQUE INDEX uq_ingestion_extraction_request ON public.ingestion_extraction_runs USING btree (draft_id, request_id)`.
- Mutability guard `CREATE TRIGGER ingestion_history_immutable BEFORE DELETE OR UPDATE OR TRUNCATE ON ingestion_extraction_runs FOR EACH STATEMENT EXECUTE FUNCTION reject_ingestion_history_changes()`.

### `ingestion_observations`

Ingestion observations. Owned by `ingestion`. Related migrations `0009`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `draft_id` | `UUID` | no | ? | FK | Internal |
| `store_id` | `UUID` | no | ? | FK | Internal |
| `field` | `VARCHAR(40)` | no | ? | ? | Internal |
| `value` | `JSONB` | no | ? | ? | Internal |
| `source` | `VARCHAR(16)` | no | ? | ? | Internal |
| `provider` | `VARCHAR(64)` | yes | ? | ? | Internal |
| `provider_reference` | `VARCHAR(200)` | yes | ? | ? | Internal |
| `extraction_id` | `UUID` | yes | ? | FK | Internal |
| `evidence_id` | `UUID` | yes | ? | FK | Internal |
| `actor_id` | `UUID` | yes | ? | FK | Internal |
| `confidence` | `INTEGER` | yes | ? | ? | Internal |
| `revision` | `INTEGER` | no | ? | ? | Internal |
| `observed_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |

- Constraint `ck_ingestion_observation_confidence` uses `CHECK (((confidence >= 0) AND (confidence <= 100)))`.
- Constraint `ck_ingestion_observation_extraction` uses `CHECK ((((source)::text = 'OCR'::text) = ((extraction_id IS NOT NULL) AND (evidence_id IS NOT NULL))))`.
- Constraint `ck_ingestion_observation_source` uses `CHECK (((source)::text = ANY ((ARRAY['APPROVED'::character varying, 'PENDING'::character varying, 'SUPPLIER'::character varying, 'PROVIDER'::character varying, 'OCR'::character varying, 'STAFF'::character varying])::text[])))`.
- Constraint `ingestion_observations_actor_id_fkey` uses `FOREIGN KEY (actor_id) REFERENCES users(id)`.
- Constraint `ingestion_observations_draft_id_evidence_id_fkey` uses `FOREIGN KEY (draft_id, evidence_id) REFERENCES ingestion_draft_evidence(draft_id, evidence_id)`.
- Constraint `ingestion_observations_draft_id_store_id_fkey` uses `FOREIGN KEY (draft_id, store_id) REFERENCES ingestion_drafts(id, store_id)`.
- Constraint `ingestion_observations_extraction_id_draft_id_evidence_id_fkey` uses `FOREIGN KEY (extraction_id, draft_id, evidence_id) REFERENCES ingestion_extraction_runs(id, draft_id, evidence_id)`.
- Constraint `ingestion_observations_pkey` uses `PRIMARY KEY (id)`.
- Constraint `uq_ingestion_observation_field` uses `UNIQUE (id, draft_id, field)`.
- Index `ingestion_observations_pkey` uses `CREATE UNIQUE INDEX ingestion_observations_pkey ON public.ingestion_observations USING btree (id)`.
- Index `ix_ingestion_observation_draft_field` uses `CREATE INDEX ix_ingestion_observation_draft_field ON public.ingestion_observations USING btree (draft_id, field)`.
- Index `uq_ingestion_observation_field` uses `CREATE UNIQUE INDEX uq_ingestion_observation_field ON public.ingestion_observations USING btree (id, draft_id, field)`.
- Mutability guard `CREATE TRIGGER ingestion_history_immutable BEFORE DELETE OR UPDATE OR TRUNCATE ON ingestion_observations FOR EACH STATEMENT EXECUTE FUNCTION reject_ingestion_history_changes()`.

### `ingestion_provider_cache`

Ingestion provider cache. Owned by `ingestion`. Related migrations `0009`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `key` | `VARCHAR(64)` | no | ? | PK | Internal |
| `result` | `JSONB` | no | ? | ? | Internal |
| `expires_at` | `TIMESTAMP WITH TIME ZONE` | no | ? | ? | Internal |

- Constraint `ingestion_provider_cache_pkey` uses `PRIMARY KEY (key)`.
- Index `ingestion_provider_cache_pkey` uses `CREATE UNIQUE INDEX ingestion_provider_cache_pkey ON public.ingestion_provider_cache USING btree (key)`.
- Index `ix_ingestion_provider_cache_expires_at` uses `CREATE INDEX ix_ingestion_provider_cache_expires_at ON public.ingestion_provider_cache USING btree (expires_at)`.

### `ingestion_supplier_catalogue`

Ingestion supplier catalogue. Owned by `ingestion`. Related migrations `0009`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `store_id` | `UUID` | no | ? | FK | Internal |
| `supplier_id` | `UUID` | no | ? | FK | Internal |
| `scheme` | `VARCHAR(16)` | no | ? | ? | Internal |
| `normalized_barcode` | `VARCHAR(64)` | no | ? | ? | Internal |
| `purchase_ref` | `VARCHAR(120)` | no | ? | ? | Internal |
| `fields` | `JSONB` | no | ? | ? | Internal |
| `authorized` | `BOOLEAN` | no | `false` | ? | Internal |
| `updated_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |

- Constraint `ingestion_supplier_catalogue_store_id_fkey` uses `FOREIGN KEY (store_id) REFERENCES stores(id)`.
- Constraint `ingestion_supplier_catalogue_supplier_id_fkey` uses `FOREIGN KEY (supplier_id) REFERENCES suppliers(id)`.
- Constraint `ingestion_supplier_catalogue_pkey` uses `PRIMARY KEY (id)`.
- Constraint `uq_ingestion_supplier_reference` uses `UNIQUE (store_id, supplier_id, scheme, normalized_barcode, purchase_ref)`.
- Index `ingestion_supplier_catalogue_pkey` uses `CREATE UNIQUE INDEX ingestion_supplier_catalogue_pkey ON public.ingestion_supplier_catalogue USING btree (id)`.
- Index `ix_ingestion_supplier_lookup` uses `CREATE INDEX ix_ingestion_supplier_lookup ON public.ingestion_supplier_catalogue USING btree (store_id, scheme, normalized_barcode)`.
- Index `uq_ingestion_supplier_reference` uses `CREATE UNIQUE INDEX uq_ingestion_supplier_reference ON public.ingestion_supplier_catalogue USING btree (store_id, supplier_id, scheme, normalized_barcode, purchase_ref)`.

### `lot_authenticity_decisions`

Lot authenticity decisions. Owned by `authenticity`. Related migrations `0008`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `lot_id` | `UUID` | no | ? | FK | Internal |
| `id` | `UUID` | no | ? | PK | Internal |
| `product_version_id` | `UUID` | no | ? | FK | Internal |
| `store_id` | `UUID` | no | ? | FK | Internal |
| `outcome` | `VARCHAR(16)` | no | ? | ? | Internal |
| `reason` | `VARCHAR(500)` | no | ? | ? | Internal |
| `risk_reasons` | `JSONB` | no | ? | ? | Internal |
| `evidence_bundle_id` | `UUID` | no | ? | FK | Internal |
| `previous_id` | `UUID` | yes | ? | FK | Internal |
| `actor_user_id` | `UUID` | no | ? | FK | Internal |
| `request_id` | `UUID` | no | ? | ? | Internal |
| `decided_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |

- Constraint `ck_lot_auth_no_self_reference` uses `CHECK ((id <> previous_id))`.
- Constraint `ck_lot_auth_outcome` uses `CHECK (((outcome)::text = ANY ((ARRAY['VERIFIED'::character varying, 'HELD'::character varying, 'REJECTED'::character varying, 'RELEASED'::character varying])::text[])))`.
- Constraint `ck_lot_auth_risk` uses `CHECK (((jsonb_typeof(risk_reasons) = 'array'::text) AND (((outcome)::text <> ALL ((ARRAY['VERIFIED'::character varying, 'RELEASED'::character varying])::text[])) OR (risk_reasons = '[]'::jsonb))))`.
- Constraint `lot_authenticity_decisions_actor_user_id_fkey` uses `FOREIGN KEY (actor_user_id) REFERENCES users(id)`.
- Constraint `lot_authenticity_decisions_evidence_bundle_id_store_id_fkey` uses `FOREIGN KEY (evidence_bundle_id, store_id) REFERENCES evidence_bundles(id, store_id)`.
- Constraint `lot_authenticity_decisions_lot_id_store_id_product_version_fkey` uses `FOREIGN KEY (lot_id, store_id, product_version_id) REFERENCES lots(id, store_id, product_version_id)`.
- Constraint `lot_authenticity_decisions_previous_id_lot_id_fkey` uses `FOREIGN KEY (previous_id, lot_id) REFERENCES lot_authenticity_decisions(id, lot_id)`.
- Constraint `lot_authenticity_decisions_product_version_id_fkey` uses `FOREIGN KEY (product_version_id) REFERENCES product_versions(id)`.
- Constraint `lot_authenticity_decisions_store_id_fkey` uses `FOREIGN KEY (store_id) REFERENCES stores(id)`.
- Constraint `lot_authenticity_decisions_pkey` uses `PRIMARY KEY (id)`.
- Constraint `uq_lot_auth_scope` uses `UNIQUE (id, lot_id)`.
- Constraint `uq_lot_auth_successor` uses `UNIQUE (previous_id)`.
- Index `lot_authenticity_decisions_pkey` uses `CREATE UNIQUE INDEX lot_authenticity_decisions_pkey ON public.lot_authenticity_decisions USING btree (id)`.
- Index `uq_lot_auth_first` uses `CREATE UNIQUE INDEX uq_lot_auth_first ON public.lot_authenticity_decisions USING btree (lot_id) WHERE (previous_id IS NULL)`.
- Index `uq_lot_auth_scope` uses `CREATE UNIQUE INDEX uq_lot_auth_scope ON public.lot_authenticity_decisions USING btree (id, lot_id)`.
- Index `uq_lot_auth_successor` uses `CREATE UNIQUE INDEX uq_lot_auth_successor ON public.lot_authenticity_decisions USING btree (previous_id)`.
- Mutability guard `CREATE TRIGGER publication_history_immutable BEFORE DELETE OR UPDATE OR TRUNCATE ON lot_authenticity_decisions FOR EACH STATEMENT EXECUTE FUNCTION reject_publication_history_changes()`.

### `product_authenticity_decisions`

Product authenticity decisions. Owned by `authenticity`. Related migrations `0008`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `product_version_id` | `UUID` | no | ? | FK | Internal |
| `store_id` | `UUID` | no | ? | FK | Internal |
| `outcome` | `VARCHAR(16)` | no | ? | ? | Internal |
| `reason` | `VARCHAR(500)` | no | ? | ? | Internal |
| `risk_reasons` | `JSONB` | no | ? | ? | Internal |
| `evidence_bundle_id` | `UUID` | no | ? | FK | Internal |
| `previous_id` | `UUID` | yes | ? | FK | Internal |
| `actor_user_id` | `UUID` | no | ? | FK | Internal |
| `request_id` | `UUID` | no | ? | ? | Internal |
| `decided_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |

- Constraint `ck_product_auth_no_self_reference` uses `CHECK ((id <> previous_id))`.
- Constraint `ck_product_auth_outcome` uses `CHECK (((outcome)::text = ANY ((ARRAY['VERIFIED'::character varying, 'HELD'::character varying, 'REJECTED'::character varying])::text[])))`.
- Constraint `ck_product_auth_risk` uses `CHECK (((jsonb_typeof(risk_reasons) = 'array'::text) AND (((outcome)::text <> 'VERIFIED'::text) OR (risk_reasons = '[]'::jsonb))))`.
- Constraint `product_authenticity_decision_previous_id_product_version__fkey` uses `FOREIGN KEY (previous_id, product_version_id, store_id) REFERENCES product_authenticity_decisions(id, product_version_id, store_id)`.
- Constraint `product_authenticity_decisions_actor_user_id_fkey` uses `FOREIGN KEY (actor_user_id) REFERENCES users(id)`.
- Constraint `product_authenticity_decisions_evidence_bundle_id_store_id_fkey` uses `FOREIGN KEY (evidence_bundle_id, store_id) REFERENCES evidence_bundles(id, store_id)`.
- Constraint `product_authenticity_decisions_product_version_id_fkey` uses `FOREIGN KEY (product_version_id) REFERENCES product_versions(id)`.
- Constraint `product_authenticity_decisions_store_id_fkey` uses `FOREIGN KEY (store_id) REFERENCES stores(id)`.
- Constraint `product_authenticity_decisions_pkey` uses `PRIMARY KEY (id)`.
- Constraint `uq_product_auth_scope` uses `UNIQUE (id, product_version_id, store_id)`.
- Constraint `uq_product_auth_successor` uses `UNIQUE (previous_id)`.
- Index `product_authenticity_decisions_pkey` uses `CREATE UNIQUE INDEX product_authenticity_decisions_pkey ON public.product_authenticity_decisions USING btree (id)`.
- Index `uq_product_auth_first` uses `CREATE UNIQUE INDEX uq_product_auth_first ON public.product_authenticity_decisions USING btree (product_version_id, store_id) WHERE (previous_id IS NULL)`.
- Index `uq_product_auth_scope` uses `CREATE UNIQUE INDEX uq_product_auth_scope ON public.product_authenticity_decisions USING btree (id, product_version_id, store_id)`.
- Index `uq_product_auth_successor` uses `CREATE UNIQUE INDEX uq_product_auth_successor ON public.product_authenticity_decisions USING btree (previous_id)`.
- Mutability guard `CREATE TRIGGER publication_history_immutable BEFORE DELETE OR UPDATE OR TRUNCATE ON product_authenticity_decisions FOR EACH STATEMENT EXECUTE FUNCTION reject_publication_history_changes()`.

### `product_data_decisions`

Product data decisions. Owned by `catalogue`. Related migrations `0008`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `product_version_id` | `UUID` | no | ? | FK | Internal |
| `store_id` | `UUID` | no | ? | FK | Internal |
| `outcome` | `VARCHAR(24)` | no | ? | ? | Internal |
| `actor_user_id` | `UUID` | no | ? | FK | Internal |
| `reason` | `VARCHAR(500)` | no | ? | ? | Internal |
| `evidence_bundle_id` | `UUID` | no | ? | FK | Internal |
| `previous_id` | `UUID` | yes | ? | FK | Internal |
| `request_id` | `UUID` | no | ? | ? | Internal |
| `decided_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |

- Constraint `ck_product_data_no_self_reference` uses `CHECK ((id <> previous_id))`.
- Constraint `ck_product_data_outcome` uses `CHECK (((outcome)::text = ANY ((ARRAY['APPROVED'::character varying, 'REJECTED'::character varying, 'CORRECTION_REQUESTED'::character varying])::text[])))`.
- Constraint `product_data_decisions_actor_user_id_fkey` uses `FOREIGN KEY (actor_user_id) REFERENCES users(id)`.
- Constraint `product_data_decisions_evidence_bundle_id_store_id_fkey` uses `FOREIGN KEY (evidence_bundle_id, store_id) REFERENCES evidence_bundles(id, store_id)`.
- Constraint `product_data_decisions_previous_id_product_version_id_stor_fkey` uses `FOREIGN KEY (previous_id, product_version_id, store_id) REFERENCES product_data_decisions(id, product_version_id, store_id)`.
- Constraint `product_data_decisions_product_version_id_fkey` uses `FOREIGN KEY (product_version_id) REFERENCES product_versions(id)`.
- Constraint `product_data_decisions_store_id_fkey` uses `FOREIGN KEY (store_id) REFERENCES stores(id)`.
- Constraint `product_data_decisions_pkey` uses `PRIMARY KEY (id)`.
- Constraint `uq_product_data_decision_scope` uses `UNIQUE (id, product_version_id, store_id)`.
- Constraint `uq_product_data_successor` uses `UNIQUE (previous_id)`.
- Index `product_data_decisions_pkey` uses `CREATE UNIQUE INDEX product_data_decisions_pkey ON public.product_data_decisions USING btree (id)`.
- Index `uq_product_data_decision_scope` uses `CREATE UNIQUE INDEX uq_product_data_decision_scope ON public.product_data_decisions USING btree (id, product_version_id, store_id)`.
- Index `uq_product_data_first` uses `CREATE UNIQUE INDEX uq_product_data_first ON public.product_data_decisions USING btree (product_version_id, store_id) WHERE (previous_id IS NULL)`.
- Index `uq_product_data_successor` uses `CREATE UNIQUE INDEX uq_product_data_successor ON public.product_data_decisions USING btree (previous_id)`.
- Mutability guard `CREATE TRIGGER publication_history_immutable BEFORE DELETE OR UPDATE OR TRUNCATE ON product_data_decisions FOR EACH STATEMENT EXECUTE FUNCTION reject_publication_history_changes()`.

### `product_label_versions`

Product label versions. Owned by `catalogue`. Related migrations `0005`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `sku_id` | `UUID` | no | ? | FK | Internal |
| `version` | `INTEGER` | no | ? | ? | Internal |
| `is_packaged_food` | `BOOLEAN` | no | ? | ? | Internal |
| `declarations` | `JSONB` | no | `'{}'::jsonb` | ? | Internal |
| `created_by` | `UUID` | no | ? | FK | Internal |
| `created_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |

- Constraint `ck_product_label_values` uses `CHECK ((jsonb_typeof(declarations) = 'object'::text))`.
- Constraint `ck_product_label_versions_number` uses `CHECK ((version > 0))`.
- Constraint `product_label_versions_created_by_fkey` uses `FOREIGN KEY (created_by) REFERENCES users(id)`.
- Constraint `product_label_versions_sku_id_fkey` uses `FOREIGN KEY (sku_id) REFERENCES skus(id)`.
- Constraint `product_label_versions_pkey` uses `PRIMARY KEY (id)`.
- Constraint `uq_product_label_versions_number` uses `UNIQUE (sku_id, version)`.
- Constraint `uq_product_label_versions_sku` uses `UNIQUE (id, sku_id)`.
- Index `product_label_versions_pkey` uses `CREATE UNIQUE INDEX product_label_versions_pkey ON public.product_label_versions USING btree (id)`.
- Index `uq_product_label_versions_number` uses `CREATE UNIQUE INDEX uq_product_label_versions_number ON public.product_label_versions USING btree (sku_id, version)`.
- Index `uq_product_label_versions_sku` uses `CREATE UNIQUE INDEX uq_product_label_versions_sku ON public.product_label_versions USING btree (id, sku_id)`.
- Mutability guard `CREATE TRIGGER product_label_versions_immutable BEFORE DELETE OR UPDATE OR TRUNCATE ON product_label_versions FOR EACH STATEMENT EXECUTE FUNCTION reject_catalogue_version_changes()`.

### `product_media`

Reviewed catalogue images distinct from private evidence. Owned by `catalogue`. Related migrations `0022`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `store_id` | `UUID` | no | ? | FK | Internal |
| `version_id` | `UUID` | no | ? | FK | Internal |
| `object_key` | `VARCHAR(256)` | no | ? | ? | Restricted provider or storage reference |
| `checksum` | `VARCHAR(64)` | no | ? | ? | Internal |
| `display_order` | `INTEGER` | no | ? | ? | Internal |
| `alt_text` | `VARCHAR(160)` | no | ? | ? | Internal |
| `width` | `INTEGER` | no | ? | ? | Internal |
| `height` | `INTEGER` | no | ? | ? | Internal |
| `size_bytes` | `INTEGER` | no | ? | ? | Internal |
| `content_type` | `VARCHAR(32)` | no | ? | ? | Internal |
| `state` | `VARCHAR(12)` | no | `'UPLOADED'::character varying` | ? | Internal |
| `uploaded_by` | `UUID` | no | ? | FK | Internal |
| `approved_by` | `UUID` | yes | ? | FK | Internal |
| `created_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |

- Constraint `ck_product_media_state` uses `CHECK (((size_bytes > 0) AND (display_order >= 0) AND (width > 0) AND (height > 0) AND ((state)::text = ANY ((ARRAY['UPLOADED'::character varying, 'APPROVED'::character varying, 'PUBLISHED'::character varying, 'ARCHIVED'::character varying])::text[]))))`.
- Constraint `product_media_approved_by_fkey` uses `FOREIGN KEY (approved_by) REFERENCES users(id)`.
- Constraint `product_media_store_id_fkey` uses `FOREIGN KEY (store_id) REFERENCES stores(id)`.
- Constraint `product_media_uploaded_by_fkey` uses `FOREIGN KEY (uploaded_by) REFERENCES users(id)`.
- Constraint `product_media_version_id_fkey` uses `FOREIGN KEY (version_id) REFERENCES product_versions(id)`.
- Constraint `product_media_pkey` uses `PRIMARY KEY (id)`.
- Constraint `product_media_object_key_key` uses `UNIQUE (object_key)`.
- Index `ix_product_media_listing` uses `CREATE INDEX ix_product_media_listing ON public.product_media USING btree (store_id, version_id, state, display_order)`.
- Index `product_media_object_key_key` uses `CREATE UNIQUE INDEX product_media_object_key_key ON public.product_media USING btree (object_key)`.
- Index `product_media_pkey` uses `CREATE UNIQUE INDEX product_media_pkey ON public.product_media USING btree (id)`.
- Mutability guard `CREATE TRIGGER business_immutable BEFORE DELETE OR UPDATE ON product_media FOR EACH ROW EXECUTE FUNCTION protect_commerce_snapshot('state', 'approved_by')`.
- Mutability guard `CREATE TRIGGER business_no_truncate BEFORE TRUNCATE ON product_media FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()`.

### `product_tax_profiles`

Product tax profiles. Owned by `taxation`. Related migrations `0012`, `0022`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `classification_id` | `UUID` | no | ? | FK | Internal |
| `hsn` | `VARCHAR(8)` | no | ? | ? | Internal |
| `cgst_bps` | `INTEGER` | no | ? | ? | Internal |
| `sgst_bps` | `INTEGER` | no | ? | ? | Internal |
| `igst_bps` | `INTEGER` | no | ? | ? | Internal |
| `tax_inclusive` | `BOOLEAN` | no | ? | ? | Internal |
| `starts_at` | `TIMESTAMP WITH TIME ZONE` | no | ? | ? | Internal |
| `ends_at` | `TIMESTAMP WITH TIME ZONE` | no | ? | ? | Internal |
| `revision` | `INTEGER` | no | ? | ? | Internal |
| `reviewed_by` | `UUID` | no | ? | FK | Internal |
| `review_reference` | `VARCHAR(120)` | no | ? | ? | Internal |
| `created_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |
| `cess_bps` | `INTEGER` | no | `0` | ? | Internal |

- Constraint `ck_product_tax_cess` uses `CHECK (((cess_bps >= 0) AND (cess_bps <= 10000)))`.
- Constraint `ck_product_tax_profile` uses `CHECK ((((hsn)::text ~ '^[0-9]{4,8}$'::text) AND ((cgst_bps >= 0) AND (cgst_bps <= 10000)) AND ((sgst_bps >= 0) AND (sgst_bps <= 10000)) AND ((cgst_bps + sgst_bps) <= 10000) AND ((igst_bps >= 0) AND (igst_bps <= 10000)) AND (starts_at < ends_at) AND (revision > 0)))`.
- Constraint `product_tax_profiles_classification_id_fkey` uses `FOREIGN KEY (classification_id) REFERENCES tax_classifications(id)`.
- Constraint `product_tax_profiles_reviewed_by_fkey` uses `FOREIGN KEY (reviewed_by) REFERENCES users(id)`.
- Constraint `product_tax_profiles_pkey` uses `PRIMARY KEY (id)`.
- Constraint `uq_product_tax_revision` uses `UNIQUE (classification_id, revision)`.
- Constraint `ex_product_tax_period` uses `EXCLUDE USING gist (classification_id WITH =, tstzrange(starts_at, ends_at, '[)'::text) WITH &&)`.
- Index `ex_product_tax_period` uses `CREATE INDEX ex_product_tax_period ON public.product_tax_profiles USING gist (classification_id, tstzrange(starts_at, ends_at, '[)'::text))`.
- Index `product_tax_profiles_pkey` uses `CREATE UNIQUE INDEX product_tax_profiles_pkey ON public.product_tax_profiles USING btree (id)`.
- Index `uq_product_tax_revision` uses `CREATE UNIQUE INDEX uq_product_tax_revision ON public.product_tax_profiles USING btree (classification_id, revision)`.
- Mutability guard `CREATE TRIGGER commerce_append_only BEFORE DELETE OR UPDATE OR TRUNCATE ON product_tax_profiles FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()`.

### `product_version_contributors`

Product version contributors. Owned by `catalogue`. Related migrations `0008`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `product_version_id` | `UUID` | no | ? | PK, FK | Internal |
| `user_id` | `UUID` | no | ? | PK, FK | Internal |

- Constraint `product_version_contributors_product_version_id_fkey` uses `FOREIGN KEY (product_version_id) REFERENCES product_versions(id)`.
- Constraint `product_version_contributors_user_id_fkey` uses `FOREIGN KEY (user_id) REFERENCES users(id)`.
- Constraint `product_version_contributors_pkey` uses `PRIMARY KEY (product_version_id, user_id)`.
- Index `product_version_contributors_pkey` uses `CREATE UNIQUE INDEX product_version_contributors_pkey ON public.product_version_contributors USING btree (product_version_id, user_id)`.
- Mutability guard `CREATE TRIGGER publication_history_immutable BEFORE DELETE OR UPDATE OR TRUNCATE ON product_version_contributors FOR EACH STATEMENT EXECUTE FUNCTION reject_publication_history_changes()`.

### `product_version_origins`

Product version origins. Owned by `catalogue`. Related migrations `0008`, `0009`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `product_version_id` | `UUID` | no | ? | PK, FK | Internal |
| `sku_id` | `UUID` | no | ? | FK | Internal |
| `store_id` | `UUID` | no | ? | FK | Internal |
| `predecessor_id` | `UUID` | yes | ? | FK | Internal |

- Constraint `ck_product_origin_predecessor` uses `CHECK ((product_version_id <> predecessor_id))`.
- Constraint `product_version_origins_predecessor_id_sku_id_fkey` uses `FOREIGN KEY (predecessor_id, sku_id) REFERENCES product_versions(id, sku_id)`.
- Constraint `product_version_origins_product_version_id_sku_id_fkey` uses `FOREIGN KEY (product_version_id, sku_id) REFERENCES product_versions(id, sku_id)`.
- Constraint `product_version_origins_store_id_fkey` uses `FOREIGN KEY (store_id) REFERENCES stores(id)`.
- Constraint `product_version_origins_pkey` uses `PRIMARY KEY (product_version_id)`.
- Index `ix_product_version_origins_store_id` uses `CREATE INDEX ix_product_version_origins_store_id ON public.product_version_origins USING btree (store_id)`.
- Index `product_version_origins_pkey` uses `CREATE UNIQUE INDEX product_version_origins_pkey ON public.product_version_origins USING btree (product_version_id)`.
- Mutability guard `CREATE TRIGGER publication_history_immutable BEFORE DELETE OR UPDATE OR TRUNCATE ON product_version_origins FOR EACH STATEMENT EXECUTE FUNCTION reject_publication_history_changes()`.

### `product_versions`

Product versions. Owned by `catalogue`. Related migrations `0005`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `sku_id` | `UUID` | no | ? | FK | Internal |
| `label_version_id` | `UUID` | no | ? | FK | Internal |
| `version` | `INTEGER` | no | ? | ? | Internal |
| `name` | `VARCHAR(200)` | no | ? | ? | Internal |
| `brand` | `VARCHAR(120)` | yes | ? | ? | Internal |
| `variant` | `VARCHAR(120)` | yes | ? | ? | Internal |
| `category_id` | `UUID` | yes | ? | FK | Internal |
| `tax_classification_id` | `UUID` | yes | ? | FK | Internal |
| `net_quantity` | `NUMERIC(12, 4)` | yes | ? | ? | Internal |
| `quantity_unit` | `VARCHAR(16)` | yes | ? | ? | Internal |
| `mrp_paise` | `INTEGER` | yes | ? | ? | Financial |
| `created_by` | `UUID` | no | ? | FK | Internal |
| `created_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |

- Constraint `ck_product_versions_mrp` uses `CHECK ((mrp_paise >= 0))`.
- Constraint `ck_product_versions_number` uses `CHECK ((version > 0))`.
- Constraint `ck_product_versions_quantity` uses `CHECK ((((net_quantity IS NULL) = (quantity_unit IS NULL)) AND (net_quantity > (0)::numeric)))`.
- Constraint `product_versions_category_id_fkey` uses `FOREIGN KEY (category_id) REFERENCES categories(id)`.
- Constraint `product_versions_created_by_fkey` uses `FOREIGN KEY (created_by) REFERENCES users(id)`.
- Constraint `product_versions_label_version_id_sku_id_fkey` uses `FOREIGN KEY (label_version_id, sku_id) REFERENCES product_label_versions(id, sku_id)`.
- Constraint `product_versions_sku_id_fkey` uses `FOREIGN KEY (sku_id) REFERENCES skus(id)`.
- Constraint `product_versions_tax_classification_id_fkey` uses `FOREIGN KEY (tax_classification_id) REFERENCES tax_classifications(id)`.
- Constraint `product_versions_pkey` uses `PRIMARY KEY (id)`.
- Constraint `uq_product_versions_number` uses `UNIQUE (sku_id, version)`.
- Constraint `uq_product_versions_sku` uses `UNIQUE (id, sku_id)`.
- Index `ix_product_versions_category_id` uses `CREATE INDEX ix_product_versions_category_id ON public.product_versions USING btree (category_id)`.
- Index `product_versions_pkey` uses `CREATE UNIQUE INDEX product_versions_pkey ON public.product_versions USING btree (id)`.
- Index `uq_product_versions_number` uses `CREATE UNIQUE INDEX uq_product_versions_number ON public.product_versions USING btree (sku_id, version)`.
- Index `uq_product_versions_sku` uses `CREATE UNIQUE INDEX uq_product_versions_sku ON public.product_versions USING btree (id, sku_id)`.
- Mutability guard `CREATE TRIGGER product_versions_immutable BEFORE DELETE OR UPDATE OR TRUNCATE ON product_versions FOR EACH STATEMENT EXECUTE FUNCTION reject_catalogue_version_changes()`.

### `products`

Products. Owned by `catalogue`. Related migrations `0005`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `created_by` | `UUID` | no | ? | FK | Internal |
| `created_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |
| `is_active` | `BOOLEAN` | no | `true` | ? | Internal |

- Constraint `products_created_by_fkey` uses `FOREIGN KEY (created_by) REFERENCES users(id)`.
- Constraint `products_pkey` uses `PRIMARY KEY (id)`.
- Index `products_pkey` uses `CREATE UNIQUE INDEX products_pkey ON public.products USING btree (id)`.

### `publication_commands`

Publication commands. Owned by `catalogue`. Related migrations `0008`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `actor_user_id` | `UUID` | no | ? | PK, FK | Internal |
| `request_id` | `UUID` | no | ? | PK | Internal |
| `fingerprint` | `VARCHAR(64)` | no | ? | ? | Internal |
| `result` | `JSONB` | yes | ? | ? | Internal |
| `created_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |

- Constraint `publication_commands_actor_user_id_fkey` uses `FOREIGN KEY (actor_user_id) REFERENCES users(id)`.
- Constraint `publication_commands_pkey` uses `PRIMARY KEY (actor_user_id, request_id)`.
- Index `publication_commands_pkey` uses `CREATE UNIQUE INDEX publication_commands_pkey ON public.publication_commands USING btree (actor_user_id, request_id)`.

### `sku_barcodes`

Sku barcodes. Owned by `catalogue`. Related migrations `0005`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `sku_id` | `UUID` | no | ? | FK | Internal |
| `scheme` | `VARCHAR(16)` | no | ? | ? | Internal |
| `normalized_code` | `VARCHAR(64)` | no | ? | ? | Internal |
| `created_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |
| `retired_at` | `TIMESTAMP WITH TIME ZONE` | yes | ? | ? | Internal |

- Constraint `ck_sku_barcodes_normalized_code` uses `CHECK (((((scheme)::text = 'GTIN'::text) AND ((normalized_code)::text ~ '^[0-9]{14}$'::text)) OR (((scheme)::text = 'INTERNAL'::text) AND (btrim((normalized_code)::text) <> ''::text))))`.
- Constraint `sku_barcodes_sku_id_fkey` uses `FOREIGN KEY (sku_id) REFERENCES skus(id)`.
- Constraint `sku_barcodes_pkey` uses `PRIMARY KEY (id)`.
- Index `ix_sku_barcodes_sku_id` uses `CREATE INDEX ix_sku_barcodes_sku_id ON public.sku_barcodes USING btree (sku_id)`.
- Index `sku_barcodes_pkey` uses `CREATE UNIQUE INDEX sku_barcodes_pkey ON public.sku_barcodes USING btree (id)`.
- Index `uq_sku_barcodes_active_code` uses `CREATE UNIQUE INDEX uq_sku_barcodes_active_code ON public.sku_barcodes USING btree (scheme, normalized_code) WHERE (retired_at IS NULL)`.

### `skus`

Skus. Owned by `catalogue`. Related migrations `0005`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `product_id` | `UUID` | no | ? | FK | Internal |
| `sku_code` | `VARCHAR(64)` | no | ? | ? | Internal |
| `is_active` | `BOOLEAN` | no | `true` | ? | Internal |

- Constraint `skus_product_id_fkey` uses `FOREIGN KEY (product_id) REFERENCES products(id)`.
- Constraint `skus_pkey` uses `PRIMARY KEY (id)`.
- Constraint `skus_sku_code_key` uses `UNIQUE (sku_code)`.
- Index `ix_skus_product_id` uses `CREATE INDEX ix_skus_product_id ON public.skus USING btree (product_id)`.
- Index `skus_pkey` uses `CREATE UNIQUE INDEX skus_pkey ON public.skus USING btree (id)`.
- Index `skus_sku_code_key` uses `CREATE UNIQUE INDEX skus_sku_code_key ON public.skus USING btree (sku_code)`.

### `store_listings`

Store listings. Owned by `catalogue`. Related migrations `0008`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `store_id` | `UUID` | no | ? | FK | Internal |
| `sku_id` | `UUID` | no | ? | FK | Internal |
| `product_version_id` | `UUID` | no | ? | FK | Internal |
| `enabled` | `BOOLEAN` | no | `false` | ? | Internal |
| `revision` | `INTEGER` | no | `0` | ? | Internal |

- Constraint `ck_store_listing_revision` uses `CHECK ((revision >= 0))`.
- Constraint `store_listings_product_version_id_sku_id_fkey` uses `FOREIGN KEY (product_version_id, sku_id) REFERENCES product_versions(id, sku_id)`.
- Constraint `store_listings_sku_id_fkey` uses `FOREIGN KEY (sku_id) REFERENCES skus(id)`.
- Constraint `store_listings_store_id_fkey` uses `FOREIGN KEY (store_id) REFERENCES stores(id)`.
- Constraint `store_listings_pkey` uses `PRIMARY KEY (id)`.
- Constraint `uq_store_listing_id_sku` uses `UNIQUE (id, sku_id)`.
- Constraint `uq_store_listing_sku` uses `UNIQUE (store_id, sku_id)`.
- Index `store_listings_pkey` uses `CREATE UNIQUE INDEX store_listings_pkey ON public.store_listings USING btree (id)`.
- Index `uq_store_listing_id_sku` uses `CREATE UNIQUE INDEX uq_store_listing_id_sku ON public.store_listings USING btree (id, sku_id)`.
- Index `uq_store_listing_sku` uses `CREATE UNIQUE INDEX uq_store_listing_sku ON public.store_listings USING btree (store_id, sku_id)`.

### `store_price_versions`

Store price versions. Owned by `catalogue`. Related migrations `0008`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `listing_id` | `UUID` | no | ? | FK | Internal |
| `sku_id` | `UUID` | no | ? | FK | Internal |
| `product_version_id` | `UUID` | no | ? | FK | Internal |
| `price_paise` | `INTEGER` | no | ? | ? | Financial |
| `currency` | `VARCHAR(3)` | no | ? | ? | Internal |
| `starts_at` | `TIMESTAMP WITH TIME ZONE` | no | ? | ? | Internal |
| `ends_at` | `TIMESTAMP WITH TIME ZONE` | no | ? | ? | Internal |
| `actor_user_id` | `UUID` | no | ? | FK | Internal |
| `reason` | `VARCHAR(500)` | no | ? | ? | Internal |
| `created_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |

- Constraint `ck_store_price_amount` uses `CHECK (((price_paise >= 0) AND ((currency)::text = 'INR'::text)))`.
- Constraint `ck_store_price_interval` uses `CHECK ((starts_at < ends_at))`.
- Constraint `store_price_versions_actor_user_id_fkey` uses `FOREIGN KEY (actor_user_id) REFERENCES users(id)`.
- Constraint `store_price_versions_listing_id_sku_id_fkey` uses `FOREIGN KEY (listing_id, sku_id) REFERENCES store_listings(id, sku_id)`.
- Constraint `store_price_versions_product_version_id_sku_id_fkey` uses `FOREIGN KEY (product_version_id, sku_id) REFERENCES product_versions(id, sku_id)`.
- Constraint `store_price_versions_pkey` uses `PRIMARY KEY (id)`.
- Index `ix_store_price_schedule` uses `CREATE INDEX ix_store_price_schedule ON public.store_price_versions USING btree (listing_id, starts_at, ends_at)`.
- Index `store_price_versions_pkey` uses `CREATE UNIQUE INDEX store_price_versions_pkey ON public.store_price_versions USING btree (id)`.
- Mutability guard `CREATE TRIGGER check_price_interval BEFORE INSERT ON store_price_versions FOR EACH ROW EXECUTE FUNCTION validate_store_price_interval()`.
- Mutability guard `CREATE TRIGGER publication_history_immutable BEFORE DELETE OR UPDATE OR TRUNCATE ON store_price_versions FOR EACH STATEMENT EXECUTE FUNCTION reject_publication_history_changes()`.

### `store_tax_contexts`

Store tax contexts. Owned by `taxation`. Related migrations `0012`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `store_id` | `UUID` | no | ? | FK | Internal |
| `origin_state` | `VARCHAR(100)` | no | ? | ? | Internal |
| `approved_postal_states` | `JSONB` | no | ? | ? | Internal |
| `seller_registration_ref` | `VARCHAR(120)` | no | ? | ? | Internal |
| `delivery_central_share_bps` | `INTEGER` | no | ? | ? | Internal |
| `starts_at` | `TIMESTAMP WITH TIME ZONE` | no | ? | ? | Internal |
| `ends_at` | `TIMESTAMP WITH TIME ZONE` | no | ? | ? | Internal |
| `revision` | `INTEGER` | no | ? | ? | Internal |
| `reviewed_by` | `UUID` | no | ? | FK | Internal |
| `review_reference` | `VARCHAR(120)` | no | ? | ? | Internal |
| `created_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |

- Constraint `ck_store_tax_context` uses `CHECK (((starts_at < ends_at) AND (revision > 0) AND ((delivery_central_share_bps >= 0) AND (delivery_central_share_bps <= 10000)) AND (jsonb_typeof(approved_postal_states) = 'object'::text) AND (approved_postal_states <> '{}'::jsonb)))`.
- Constraint `store_tax_contexts_reviewed_by_fkey` uses `FOREIGN KEY (reviewed_by) REFERENCES users(id)`.
- Constraint `store_tax_contexts_store_id_fkey` uses `FOREIGN KEY (store_id) REFERENCES stores(id)`.
- Constraint `store_tax_contexts_pkey` uses `PRIMARY KEY (id)`.
- Constraint `uq_store_tax_revision` uses `UNIQUE (store_id, revision)`.
- Constraint `ex_store_tax_period` uses `EXCLUDE USING gist (store_id WITH =, tstzrange(starts_at, ends_at, '[)'::text) WITH &&)`.
- Index `ex_store_tax_period` uses `CREATE INDEX ex_store_tax_period ON public.store_tax_contexts USING gist (store_id, tstzrange(starts_at, ends_at, '[)'::text))`.
- Index `store_tax_contexts_pkey` uses `CREATE UNIQUE INDEX store_tax_contexts_pkey ON public.store_tax_contexts USING btree (id)`.
- Index `uq_store_tax_revision` uses `CREATE UNIQUE INDEX uq_store_tax_revision ON public.store_tax_contexts USING btree (store_id, revision)`.
- Mutability guard `CREATE TRIGGER commerce_append_only BEFORE DELETE OR UPDATE OR TRUNCATE ON store_tax_contexts FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()`.

### `suppliers`

Suppliers. Owned by `catalogue`. Related migrations `0005`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `code` | `VARCHAR(32)` | no | ? | ? | Internal |
| `name` | `VARCHAR(200)` | no | ? | ? | Internal |
| `is_active` | `BOOLEAN` | no | `true` | ? | Internal |

- Constraint `suppliers_pkey` uses `PRIMARY KEY (id)`.
- Constraint `suppliers_code_key` uses `UNIQUE (code)`.
- Index `suppliers_code_key` uses `CREATE UNIQUE INDEX suppliers_code_key ON public.suppliers USING btree (code)`.
- Index `suppliers_pkey` uses `CREATE UNIQUE INDEX suppliers_pkey ON public.suppliers USING btree (id)`.

### `tax_classifications`

Tax classifications. Owned by `taxation`. Related migrations `0005`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `code` | `VARCHAR(32)` | no | ? | ? | Internal |
| `description` | `VARCHAR(200)` | no | ? | ? | Internal |

- Constraint `tax_classifications_pkey` uses `PRIMARY KEY (id)`.
- Constraint `tax_classifications_code_key` uses `UNIQUE (code)`.
- Index `tax_classifications_code_key` uses `CREATE UNIQUE INDEX tax_classifications_code_key ON public.tax_classifications USING btree (code)`.
- Index `tax_classifications_pkey` uses `CREATE UNIQUE INDEX tax_classifications_pkey ON public.tax_classifications USING btree (id)`.

## Inventory and planning

### `bins`

Bins. Owned by `inventory`. Related migrations `0006`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `store_id` | `UUID` | no | ? | FK | Internal |
| `code` | `VARCHAR(64)` | no | ? | ? | Internal |
| `is_active` | `BOOLEAN` | no | `true` | ? | Internal |

- Constraint `bins_store_id_fkey` uses `FOREIGN KEY (store_id) REFERENCES stores(id)`.
- Constraint `bins_pkey` uses `PRIMARY KEY (id)`.
- Constraint `uq_bins_id_store` uses `UNIQUE (id, store_id)`.
- Constraint `uq_bins_store_code` uses `UNIQUE (store_id, code)`.
- Index `bins_pkey` uses `CREATE UNIQUE INDEX bins_pkey ON public.bins USING btree (id)`.
- Index `uq_bins_id_store` uses `CREATE UNIQUE INDEX uq_bins_id_store ON public.bins USING btree (id, store_id)`.
- Index `uq_bins_store_code` uses `CREATE UNIQUE INDEX uq_bins_store_code ON public.bins USING btree (store_id, code)`.

### `blocked_custody`

Blocked custody. Owned by `inventory`. Related migrations `0010`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `lot_id` | `UUID` | no | ? | PK, FK | Internal |
| `bin_id` | `UUID` | no | ? | PK, FK | Internal |
| `cause` | `VARCHAR(24)` | no | ? | PK | Internal |
| `quantity` | `BIGINT` | no | ? | ? | Internal |

- Constraint `ck_blocked_custody_cause` uses `CHECK (((cause)::text = ANY ((ARRAY['RECEIVING'::character varying, 'AUTHENTICITY_HOLD'::character varying, 'EXPIRY'::character varying, 'SHORT_SHELF_LIFE'::character varying, 'MISSING_EXPIRY'::character varying, 'DAMAGE'::character varying, 'RECALL'::character varying, 'RETURNED'::character varying, 'OTHER'::character varying, 'UNCLASSIFIED'::character varying])::text[])))`.
- Constraint `ck_blocked_custody_quantity` uses `CHECK ((quantity > 0))`.
- Constraint `blocked_custody_lot_id_bin_id_fkey` uses `FOREIGN KEY (lot_id, bin_id) REFERENCES lot_bin_balances(lot_id, bin_id)`.
- Constraint `blocked_custody_pkey` uses `PRIMARY KEY (lot_id, bin_id, cause)`.
- Index `blocked_custody_pkey` uses `CREATE UNIQUE INDEX blocked_custody_pkey ON public.blocked_custody USING btree (lot_id, bin_id, cause)`.

### `capacity_allocations`

Capacity allocations. Owned by `delivery_capacity`. Related migrations `0012`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `order_id` | `UUID` | no | ? | FK | Internal |
| `store_id` | `UUID` | no | ? | FK | Internal |
| `window_id` | `UUID` | no | ? | FK | Internal |
| `orders` | `INTEGER` | no | ? | ? | Internal |
| `item_units` | `INTEGER` | no | ? | ? | Internal |
| `state` | `VARCHAR(12)` | no | `'HELD'::character varying` | ? | Internal |
| `created_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |
| `released_at` | `TIMESTAMP WITH TIME ZONE` | yes | ? | ? | Internal |

- Constraint `ck_capacity_allocation_state` uses `CHECK (((orders > 0) AND (item_units > 0) AND ((((state)::text = ANY ((ARRAY['HELD'::character varying, 'COMMITTED'::character varying, 'CONSUMED'::character varying])::text[])) AND (released_at IS NULL)) OR (((state)::text = 'RELEASED'::text) AND (released_at IS NOT NULL)))))`.
- Constraint `capacity_allocations_order_id_store_id_fkey` uses `FOREIGN KEY (order_id, store_id) REFERENCES orders(id, store_id)`.
- Constraint `capacity_allocations_window_id_store_id_fkey` uses `FOREIGN KEY (window_id, store_id) REFERENCES capacity_windows(id, store_id)`.
- Constraint `capacity_allocations_pkey` uses `PRIMARY KEY (id)`.
- Index `capacity_allocations_pkey` uses `CREATE UNIQUE INDEX capacity_allocations_pkey ON public.capacity_allocations USING btree (id)`.
- Index `ix_capacity_allocation_window` uses `CREATE INDEX ix_capacity_allocation_window ON public.capacity_allocations USING btree (window_id)`.
- Index `uq_capacity_allocation_live_order` uses `CREATE UNIQUE INDEX uq_capacity_allocation_live_order ON public.capacity_allocations USING btree (order_id) WHERE ((state)::text <> 'RELEASED'::text)`.
- Mutability guard `CREATE TRIGGER commerce_no_truncate BEFORE TRUNCATE ON capacity_allocations FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()`.
- Mutability guard `CREATE TRIGGER commerce_snapshot_immutable BEFORE DELETE OR UPDATE ON capacity_allocations FOR EACH ROW EXECUTE FUNCTION protect_commerce_snapshot('state', 'released_at')`.

### `capacity_policies`

Capacity policies. Owned by `delivery_capacity`. Related migrations `0011`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `store_id` | `UUID` | no | ? | FK | Internal |
| `starts_at` | `TIMESTAMP WITH TIME ZONE` | no | ? | ? | Internal |
| `ends_at` | `TIMESTAMP WITH TIME ZONE` | no | ? | ? | Internal |
| `window_minutes` | `INTEGER` | no | `30` | ? | Internal |
| `max_orders` | `INTEGER` | no | ? | ? | Internal |
| `max_item_units` | `INTEGER` | no | ? | ? | Internal |
| `status` | `VARCHAR(8)` | no | `'ACTIVE'::character varying` | ? | Internal |
| `revision` | `INTEGER` | no | ? | ? | Internal |
| `actor_id` | `UUID` | no | ? | FK | Internal |
| `reason` | `VARCHAR(500)` | no | ? | ? | Internal |
| `created_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |

- Constraint `ck_capacity_policy_bounds` uses `CHECK (((starts_at < ends_at) AND ((window_minutes >= 5) AND (window_minutes <= 240)) AND (max_orders > 0) AND (max_item_units > 0) AND (revision > 0) AND ((status)::text = ANY ((ARRAY['ACTIVE'::character varying, 'DISABLED'::character varying])::text[]))))`.
- Constraint `capacity_policies_actor_id_fkey` uses `FOREIGN KEY (actor_id) REFERENCES users(id)`.
- Constraint `capacity_policies_store_id_fkey` uses `FOREIGN KEY (store_id) REFERENCES stores(id)`.
- Constraint `capacity_policies_pkey` uses `PRIMARY KEY (id)`.
- Constraint `uq_capacity_policy_limits` uses `UNIQUE (id, store_id, max_orders, max_item_units)`.
- Constraint `uq_capacity_policy_revision` uses `UNIQUE (store_id, revision)`.
- Constraint `ex_capacity_policy_period` uses `EXCLUDE USING gist (store_id WITH =, tstzrange(starts_at, ends_at, '[)'::text) WITH &&)`.
- Index `capacity_policies_pkey` uses `CREATE UNIQUE INDEX capacity_policies_pkey ON public.capacity_policies USING btree (id)`.
- Index `ex_capacity_policy_period` uses `CREATE INDEX ex_capacity_policy_period ON public.capacity_policies USING gist (store_id, tstzrange(starts_at, ends_at, '[)'::text))`.
- Index `uq_capacity_policy_limits` uses `CREATE UNIQUE INDEX uq_capacity_policy_limits ON public.capacity_policies USING btree (id, store_id, max_orders, max_item_units)`.
- Index `uq_capacity_policy_revision` uses `CREATE UNIQUE INDEX uq_capacity_policy_revision ON public.capacity_policies USING btree (store_id, revision)`.
- Mutability guard `CREATE TRIGGER delivery_version_immutable BEFORE DELETE OR UPDATE OR TRUNCATE ON capacity_policies FOR EACH STATEMENT EXECUTE FUNCTION reject_delivery_version_changes()`.

### `capacity_windows`

Capacity windows. Owned by `delivery_capacity`. Related migrations `0011`, `0012`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `policy_id` | `UUID` | no | ? | FK | Internal |
| `store_id` | `UUID` | no | ? | FK | Internal |
| `starts_at` | `TIMESTAMP WITH TIME ZONE` | no | ? | ? | Internal |
| `ends_at` | `TIMESTAMP WITH TIME ZONE` | no | ? | ? | Internal |
| `max_orders` | `INTEGER` | no | ? | FK | Internal |
| `max_item_units` | `INTEGER` | no | ? | FK | Internal |
| `held_orders` | `INTEGER` | no | `0` | ? | Internal |
| `committed_orders` | `INTEGER` | no | `0` | ? | Internal |
| `consumed_orders` | `INTEGER` | no | `0` | ? | Internal |
| `held_item_units` | `INTEGER` | no | `0` | ? | Internal |
| `committed_item_units` | `INTEGER` | no | `0` | ? | Internal |
| `consumed_item_units` | `INTEGER` | no | `0` | ? | Internal |
| `status` | `VARCHAR(9)` | no | `'OPEN'::character varying` | ? | Internal |
| `revision` | `INTEGER` | no | `1` | ? | Internal |
| `created_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |

- Constraint `ck_capacity_window_bounds` uses `CHECK (((starts_at < ends_at) AND (revision > 0) AND ((status)::text = ANY ((ARRAY['OPEN'::character varying, 'SUSPENDED'::character varying])::text[]))))`.
- Constraint `ck_capacity_window_item_units` uses `CHECK (((held_item_units >= 0) AND (committed_item_units >= 0) AND (consumed_item_units >= 0) AND ((((held_item_units)::bigint + committed_item_units) + consumed_item_units) <= max_item_units)))`.
- Constraint `ck_capacity_window_orders` uses `CHECK (((held_orders >= 0) AND (committed_orders >= 0) AND (consumed_orders >= 0) AND ((((held_orders)::bigint + committed_orders) + consumed_orders) <= max_orders)))`.
- Constraint `capacity_windows_policy_id_store_id_max_orders_max_item_un_fkey` uses `FOREIGN KEY (policy_id, store_id, max_orders, max_item_units) REFERENCES capacity_policies(id, store_id, max_orders, max_item_units)`.
- Constraint `capacity_windows_pkey` uses `PRIMARY KEY (id)`.
- Constraint `uq_capacity_window_start` uses `UNIQUE (store_id, starts_at)`.
- Constraint `uq_capacity_window_store` uses `UNIQUE (id, store_id)`.
- Constraint `ex_capacity_window_period` uses `EXCLUDE USING gist (store_id WITH =, tstzrange(starts_at, ends_at, '[)'::text) WITH &&)`.
- Index `capacity_windows_pkey` uses `CREATE UNIQUE INDEX capacity_windows_pkey ON public.capacity_windows USING btree (id)`.
- Index `ex_capacity_window_period` uses `CREATE INDEX ex_capacity_window_period ON public.capacity_windows USING gist (store_id, tstzrange(starts_at, ends_at, '[)'::text))`.
- Index `uq_capacity_window_start` uses `CREATE UNIQUE INDEX uq_capacity_window_start ON public.capacity_windows USING btree (store_id, starts_at)`.
- Index `uq_capacity_window_store` uses `CREATE UNIQUE INDEX uq_capacity_window_store ON public.capacity_windows USING btree (id, store_id)`.
- Mutability guard `CREATE TRIGGER capacity_window_policy_immutable BEFORE UPDATE ON capacity_windows FOR EACH ROW EXECUTE FUNCTION protect_capacity_window_policy()`.

### `delivery_fee_rules`

Delivery fee rules. Owned by `delivery_pricing`. Related migrations `0011`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `store_id` | `UUID` | no | ? | FK | Internal |
| `service_area_id` | `UUID` | no | ? | FK | Internal |
| `fee_paise` | `BIGINT` | no | ? | ? | Financial |
| `currency` | `VARCHAR(3)` | no | `'INR'::character varying` | ? | Internal |
| `tax_profile_id` | `UUID` | no | ? | FK | Internal |
| `starts_at` | `TIMESTAMP WITH TIME ZONE` | no | ? | ? | Internal |
| `ends_at` | `TIMESTAMP WITH TIME ZONE` | no | ? | ? | Internal |
| `status` | `VARCHAR(8)` | no | `'ACTIVE'::character varying` | ? | Internal |
| `revision` | `INTEGER` | no | ? | ? | Internal |
| `actor_id` | `UUID` | no | ? | FK | Internal |
| `reason` | `VARCHAR(500)` | no | ? | ? | Internal |
| `created_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |

- Constraint `ck_delivery_fee_amount` uses `CHECK (((fee_paise >= 0) AND ((currency)::text = 'INR'::text) AND (revision > 0)))`.
- Constraint `ck_delivery_fee_period` uses `CHECK (((starts_at < ends_at) AND ((status)::text = ANY ((ARRAY['ACTIVE'::character varying, 'DISABLED'::character varying])::text[]))))`.
- Constraint `delivery_fee_rules_actor_id_fkey` uses `FOREIGN KEY (actor_id) REFERENCES users(id)`.
- Constraint `delivery_fee_rules_store_id_service_area_id_fkey` uses `FOREIGN KEY (store_id, service_area_id) REFERENCES store_service_areas(store_id, service_area_id)`.
- Constraint `delivery_fee_rules_tax_profile_id_fkey` uses `FOREIGN KEY (tax_profile_id) REFERENCES delivery_tax_profiles(id)`.
- Constraint `delivery_fee_rules_pkey` uses `PRIMARY KEY (id)`.
- Constraint `uq_delivery_fee_revision` uses `UNIQUE (store_id, service_area_id, revision)`.
- Constraint `ex_delivery_fee_period` uses `EXCLUDE USING gist (store_id WITH =, service_area_id WITH =, tstzrange(starts_at, ends_at, '[)'::text) WITH &&)`.
- Index `delivery_fee_rules_pkey` uses `CREATE UNIQUE INDEX delivery_fee_rules_pkey ON public.delivery_fee_rules USING btree (id)`.
- Index `ex_delivery_fee_period` uses `CREATE INDEX ex_delivery_fee_period ON public.delivery_fee_rules USING gist (store_id, service_area_id, tstzrange(starts_at, ends_at, '[)'::text))`.
- Index `uq_delivery_fee_revision` uses `CREATE UNIQUE INDEX uq_delivery_fee_revision ON public.delivery_fee_rules USING btree (store_id, service_area_id, revision)`.
- Mutability guard `CREATE TRIGGER delivery_version_immutable BEFORE DELETE OR UPDATE OR TRUNCATE ON delivery_fee_rules FOR EACH STATEMENT EXECUTE FUNCTION reject_delivery_version_changes()`.

### `inventory_damage_observations`

Inventory damage observations. Owned by `inventory`. Related migrations `0010`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `store_id` | `UUID` | no | ? | FK | Internal |
| `lot_id` | `UUID` | no | ? | FK | Internal |
| `bin_id` | `UUID` | no | ? | FK | Internal |
| `evidence_id` | `UUID` | no | ? | FK | Internal |
| `actor_id` | `UUID` | no | ? | FK | Internal |
| `cause` | `VARCHAR(24)` | no | ? | ? | Internal |
| `quantity` | `BIGINT` | no | ? | ? | Internal |
| `revision` | `BIGINT` | no | ? | ? | Internal |
| `reason` | `VARCHAR(500)` | no | ? | ? | Internal |
| `deferred` | `BOOLEAN` | no | ? | ? | Internal |
| `request_id` | `UUID` | no | ? | ? | Internal |
| `created_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |

- Constraint `ck_damage_observation_cause` uses `CHECK (((cause)::text = ANY ((ARRAY['DAMAGE'::character varying, 'RECALL'::character varying, 'OTHER'::character varying])::text[])))`.
- Constraint `ck_damage_observation_quantity` uses `CHECK (((quantity > 0) AND (revision >= 1)))`.
- Constraint `inventory_damage_observations_actor_id_fkey` uses `FOREIGN KEY (actor_id) REFERENCES users(id)`.
- Constraint `inventory_damage_observations_evidence_id_store_id_fkey` uses `FOREIGN KEY (evidence_id, store_id) REFERENCES evidence_objects(id, store_id)`.
- Constraint `inventory_damage_observations_lot_id_bin_id_store_id_fkey` uses `FOREIGN KEY (lot_id, bin_id, store_id) REFERENCES lot_bin_balances(lot_id, bin_id, store_id)`.
- Constraint `inventory_damage_observations_pkey` uses `PRIMARY KEY (id)`.
- Index `inventory_damage_observations_pkey` uses `CREATE UNIQUE INDEX inventory_damage_observations_pkey ON public.inventory_damage_observations USING btree (id)`.
- Index `ix_damage_observations_store_id` uses `CREATE INDEX ix_damage_observations_store_id ON public.inventory_damage_observations USING btree (store_id, id)`.
- Mutability guard `CREATE TRIGGER inventory_history_immutable BEFORE DELETE OR UPDATE OR TRUNCATE ON inventory_damage_observations FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()`.

### `inventory_exceptions`

Inventory exceptions. Owned by `inventory`. Related migrations `0010`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `store_id` | `UUID` | no | ? | FK | Internal |
| `lot_id` | `UUID` | yes | ? | FK | Internal |
| `sku_id` | `UUID` | yes | ? | FK | Internal |
| `issue_key` | `VARCHAR(150)` | no | ? | ? | Internal |
| `code` | `VARCHAR(50)` | no | ? | ? | Internal |
| `details` | `JSONB` | no | ? | ? | Internal |
| `request_id` | `UUID` | no | ? | ? | Internal |
| `opened_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |
| `last_seen_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |
| `acknowledged_at` | `TIMESTAMP WITH TIME ZONE` | yes | ? | ? | Internal |
| `acknowledged_by` | `UUID` | yes | ? | FK | Internal |
| `acknowledgement` | `VARCHAR(500)` | yes | ? | ? | Internal |
| `resolved_at` | `TIMESTAMP WITH TIME ZONE` | yes | ? | ? | Internal |

- Constraint `inventory_exceptions_acknowledged_by_fkey` uses `FOREIGN KEY (acknowledged_by) REFERENCES users(id)`.
- Constraint `inventory_exceptions_lot_id_store_id_fkey` uses `FOREIGN KEY (lot_id, store_id) REFERENCES lots(id, store_id)`.
- Constraint `inventory_exceptions_sku_id_fkey` uses `FOREIGN KEY (sku_id) REFERENCES skus(id)`.
- Constraint `inventory_exceptions_store_id_fkey` uses `FOREIGN KEY (store_id) REFERENCES stores(id)`.
- Constraint `inventory_exceptions_pkey` uses `PRIMARY KEY (id)`.
- Constraint `uq_inventory_exception_issue` uses `UNIQUE (store_id, issue_key)`.
- Index `inventory_exceptions_pkey` uses `CREATE UNIQUE INDEX inventory_exceptions_pkey ON public.inventory_exceptions USING btree (id)`.
- Index `ix_inventory_exceptions_store_id` uses `CREATE INDEX ix_inventory_exceptions_store_id ON public.inventory_exceptions USING btree (store_id, id)`.
- Index `uq_inventory_exception_issue` uses `CREATE UNIQUE INDEX uq_inventory_exception_issue ON public.inventory_exceptions USING btree (store_id, issue_key)`.

### `inventory_reconciliation_runs`

Inventory reconciliation runs. Owned by `inventory`. Related migrations `0010`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `store_id` | `UUID` | no | ? | FK | Internal |
| `request_id` | `UUID` | no | ? | ? | Internal |
| `actor_id` | `UUID` | yes | ? | FK | Internal |
| `issue_count` | `INTEGER` | no | ? | ? | Internal |
| `findings` | `JSONB` | no | ? | ? | Internal |
| `created_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |

- Constraint `ck_reconciliation_issue_count` uses `CHECK (((issue_count >= 0) AND (jsonb_array_length(findings) = issue_count)))`.
- Constraint `inventory_reconciliation_runs_actor_id_fkey` uses `FOREIGN KEY (actor_id) REFERENCES users(id)`.
- Constraint `inventory_reconciliation_runs_store_id_fkey` uses `FOREIGN KEY (store_id) REFERENCES stores(id)`.
- Constraint `inventory_reconciliation_runs_pkey` uses `PRIMARY KEY (id)`.
- Constraint `uq_reconciliation_run_request` uses `UNIQUE NULLS NOT DISTINCT (store_id, actor_id, request_id)`.
- Index `inventory_reconciliation_runs_pkey` uses `CREATE UNIQUE INDEX inventory_reconciliation_runs_pkey ON public.inventory_reconciliation_runs USING btree (id)`.
- Index `ix_reconciliation_runs_store_time` uses `CREATE INDEX ix_reconciliation_runs_store_time ON public.inventory_reconciliation_runs USING btree (store_id, created_at)`.
- Index `uq_reconciliation_run_request` uses `CREATE UNIQUE INDEX uq_reconciliation_run_request ON public.inventory_reconciliation_runs USING btree (store_id, actor_id, request_id) NULLS NOT DISTINCT`.
- Mutability guard `CREATE TRIGGER inventory_history_immutable BEFORE DELETE OR UPDATE OR TRUNCATE ON inventory_reconciliation_runs FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()`.

### `inventory_requests`

Inventory requests. Owned by `inventory`. Related migrations `0010`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `store_id` | `UUID` | no | ? | FK | Internal |
| `lot_id` | `UUID` | no | ? | FK | Internal |
| `bin_id` | `UUID` | no | ? | FK | Internal |
| `count_line_id` | `UUID` | yes | ? | FK | Internal |
| `maker_id` | `UUID` | no | ? | FK | Internal |
| `reviewer_id` | `UUID` | yes | ? | FK | Internal |
| `evidence_id` | `UUID` | no | ? | FK | Internal |
| `kind` | `VARCHAR(16)` | no | ? | ? | Internal |
| `state` | `VARCHAR(16)` | no | `'PENDING'::character varying` | ? | Internal |
| `cause` | `VARCHAR(24)` | yes | ? | ? | Internal |
| `quantity` | `BIGINT` | no | ? | ? | Internal |
| `revision` | `BIGINT` | no | ? | ? | Internal |
| `reason` | `VARCHAR(500)` | no | ? | ? | Internal |
| `decision_reason` | `VARCHAR(500)` | yes | ? | ? | Internal |
| `created_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |
| `decided_at` | `TIMESTAMP WITH TIME ZONE` | yes | ? | ? | Internal |

- Constraint `ck_inventory_request_kind` uses `CHECK (((((kind)::text = 'ADJUSTMENT'::text) AND (count_line_id IS NOT NULL) AND (cause IS NULL)) OR (((kind)::text = 'DISPOSAL'::text) AND (count_line_id IS NULL) AND (cause IS NOT NULL) AND ((cause)::text = ANY ((ARRAY['DAMAGE'::character varying, 'EXPIRY'::character varying, 'SHORT_SHELF_LIFE'::character varying])::text[])))))`.
- Constraint `ck_inventory_request_quantity` uses `CHECK (((quantity > 0) AND (revision >= 1)))`.
- Constraint `ck_inventory_request_review` uses `CHECK (((((state)::text = 'PENDING'::text) AND (reviewer_id IS NULL) AND (decided_at IS NULL) AND (decision_reason IS NULL)) OR (((state)::text = ANY ((ARRAY['APPROVED'::character varying, 'REJECTED'::character varying])::text[])) AND (reviewer_id IS NOT NULL) AND (reviewer_id <> maker_id) AND (decided_at IS NOT NULL) AND (decision_reason IS NOT NULL))))`.
- Constraint `inventory_requests_count_line_id_store_id_lot_id_bin_id_fkey` uses `FOREIGN KEY (count_line_id, store_id, lot_id, bin_id) REFERENCES stock_count_lines(id, store_id, lot_id, bin_id)`.
- Constraint `inventory_requests_evidence_id_store_id_fkey` uses `FOREIGN KEY (evidence_id, store_id) REFERENCES evidence_objects(id, store_id)`.
- Constraint `inventory_requests_lot_id_bin_id_store_id_fkey` uses `FOREIGN KEY (lot_id, bin_id, store_id) REFERENCES lot_bin_balances(lot_id, bin_id, store_id)`.
- Constraint `inventory_requests_maker_id_fkey` uses `FOREIGN KEY (maker_id) REFERENCES users(id)`.
- Constraint `inventory_requests_reviewer_id_fkey` uses `FOREIGN KEY (reviewer_id) REFERENCES users(id)`.
- Constraint `inventory_requests_pkey` uses `PRIMARY KEY (id)`.
- Index `inventory_requests_pkey` uses `CREATE UNIQUE INDEX inventory_requests_pkey ON public.inventory_requests USING btree (id)`.
- Index `ix_inventory_requests_store_id` uses `CREATE INDEX ix_inventory_requests_store_id ON public.inventory_requests USING btree (store_id, id)`.
- Index `uq_inventory_request_active_count` uses `CREATE UNIQUE INDEX uq_inventory_request_active_count ON public.inventory_requests USING btree (count_line_id) WHERE (((state)::text = ANY ((ARRAY['PENDING'::character varying, 'APPROVED'::character varying])::text[])) AND (count_line_id IS NOT NULL))`.

### `lot_bin_balances`

Lot bin balances. Owned by `inventory`. Related migrations `0010`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `lot_id` | `UUID` | no | ? | PK, FK | Internal |
| `bin_id` | `UUID` | no | ? | PK, FK | Internal |
| `store_id` | `UUID` | no | ? | FK | Internal |
| `physical_on_hand` | `BIGINT` | no | `'0'::bigint` | ? | Internal |
| `sellable_on_hand` | `BIGINT` | no | `'0'::bigint` | ? | Internal |
| `reserved` | `BIGINT` | no | `'0'::bigint` | ? | Internal |
| `picked_for_orders` | `BIGINT` | no | `'0'::bigint` | ? | Internal |
| `blocked_on_hand` | `BIGINT` | no | `'0'::bigint` | ? | Internal |

- Constraint `ck_lot_bins_buckets` uses `CHECK (((physical_on_hand = ((sellable_on_hand + picked_for_orders) + blocked_on_hand)) AND (blocked_on_hand >= 0) AND (picked_for_orders >= 0) AND (reserved >= 0) AND (reserved <= sellable_on_hand)))`.
- Constraint `lot_bin_balances_bin_id_store_id_fkey` uses `FOREIGN KEY (bin_id, store_id) REFERENCES bins(id, store_id)`.
- Constraint `lot_bin_balances_lot_id_store_id_fkey` uses `FOREIGN KEY (lot_id, store_id) REFERENCES lots(id, store_id)`.
- Constraint `lot_bin_balances_pkey` uses `PRIMARY KEY (lot_id, bin_id)`.
- Constraint `uq_lot_bins_scope` uses `UNIQUE (lot_id, bin_id, store_id)`.
- Index `ix_lot_bins_store_bin` uses `CREATE INDEX ix_lot_bins_store_bin ON public.lot_bin_balances USING btree (store_id, bin_id)`.
- Index `lot_bin_balances_pkey` uses `CREATE UNIQUE INDEX lot_bin_balances_pkey ON public.lot_bin_balances USING btree (lot_id, bin_id)`.
- Index `uq_lot_bins_scope` uses `CREATE UNIQUE INDEX uq_lot_bins_scope ON public.lot_bin_balances USING btree (lot_id, bin_id, store_id)`.

### `lots`

Lots. Owned by `inventory`. Related migrations `0006`, `0008`, `0009`, `0010`, `0012`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `stock_receipt_id` | `UUID` | no | ? | FK | Internal |
| `line_number` | `INTEGER` | no | ? | ? | Internal |
| `store_id` | `UUID` | no | ? | FK | Internal |
| `sku_id` | `UUID` | no | ? | FK | Internal |
| `bin_id` | `UUID` | no | ? | FK | Internal |
| `product_version_id` | `UUID` | no | ? | FK | Internal |
| `label_version_id` | `UUID` | no | ? | FK | Internal |
| `batch_no` | `VARCHAR(100)` | no | ? | ? | Internal |
| `manufactured_on` | `DATE` | yes | ? | ? | Internal |
| `expires_on` | `DATE` | yes | ? | ? | Internal |
| `pack_mrp_paise` | `BIGINT` | no | ? | ? | Financial |
| `status` | `VARCHAR(16)` | no | `'PENDING'::character varying` | ? | Internal |
| `physical_on_hand` | `BIGINT` | no | `'0'::bigint` | ? | Internal |
| `sellable_on_hand` | `BIGINT` | no | `'0'::bigint` | ? | Internal |
| `reserved` | `BIGINT` | no | `'0'::bigint` | ? | Internal |
| `picked_for_orders` | `BIGINT` | no | `'0'::bigint` | ? | Internal |
| `blocked_on_hand` | `BIGINT` | no | `'0'::bigint` | ? | Internal |
| `blocked_cause` | `VARCHAR(24)` | no | `'UNCLASSIFIED'::character varying` | ? | Internal |
| `safety_hold` | `BOOLEAN` | no | `false` | ? | Internal |

- Constraint `ck_lots_blocked_cause` uses `CHECK (((blocked_cause)::text = ANY ((ARRAY['NONE'::character varying, 'RECEIVING'::character varying, 'AUTHENTICITY_HOLD'::character varying, 'DAMAGE'::character varying, 'EXPIRY'::character varying, 'OTHER'::character varying, 'UNCLASSIFIED'::character varying, 'SHORT_SHELF_LIFE'::character varying, 'MISSING_EXPIRY'::character varying, 'RECALL'::character varying, 'RETURNED'::character varying, 'MIXED'::character varying])::text[])))`.
- Constraint `ck_lots_blocked_cause_present` uses `CHECK (((blocked_on_hand = 0) OR ((blocked_cause)::text <> 'NONE'::text)))`.
- Constraint `ck_lots_buckets` uses `CHECK (((physical_on_hand = ((sellable_on_hand + picked_for_orders) + blocked_on_hand)) AND (blocked_on_hand >= 0) AND (picked_for_orders >= 0) AND (reserved >= 0) AND (reserved <= sellable_on_hand)))`.
- Constraint `ck_lots_date_order` uses `CHECK ((manufactured_on <= expires_on))`.
- Constraint `ck_lots_pack_mrp` uses `CHECK ((pack_mrp_paise >= 0))`.
- Constraint `ck_lots_receipt_line` uses `CHECK ((line_number > 0))`.
- Constraint `ck_lots_status` uses `CHECK (((status)::text = ANY ((ARRAY['PENDING'::character varying, 'LIVE'::character varying, 'HELD'::character varying, 'EXPIRED'::character varying, 'REJECTED'::character varying])::text[])))`.
- Constraint `lots_bin_id_store_id_fkey` uses `FOREIGN KEY (bin_id, store_id) REFERENCES bins(id, store_id)`.
- Constraint `lots_label_version_id_sku_id_fkey` uses `FOREIGN KEY (label_version_id, sku_id) REFERENCES product_label_versions(id, sku_id)`.
- Constraint `lots_product_version_id_sku_id_fkey` uses `FOREIGN KEY (product_version_id, sku_id) REFERENCES product_versions(id, sku_id)`.
- Constraint `lots_stock_receipt_id_store_id_fkey` uses `FOREIGN KEY (stock_receipt_id, store_id) REFERENCES stock_receipts(id, store_id)`.
- Constraint `lots_store_id_sku_id_fkey` uses `FOREIGN KEY (store_id, sku_id) REFERENCES store_inventory(store_id, sku_id)`.
- Constraint `lots_pkey` uses `PRIMARY KEY (id)`.
- Constraint `uq_lot_allocation_scope` uses `UNIQUE (id, store_id, sku_id, product_version_id)`.
- Constraint `uq_lots_auth_scope` uses `UNIQUE (id, store_id, product_version_id)`.
- Constraint `uq_lots_id_store` uses `UNIQUE (id, store_id)`.
- Constraint `uq_lots_receipt_line` uses `UNIQUE (stock_receipt_id, line_number)`.
- Index `ix_lots_store_expiry` uses `CREATE INDEX ix_lots_store_expiry ON public.lots USING btree (store_id, expires_on, id)`.
- Index `ix_lots_store_sku` uses `CREATE INDEX ix_lots_store_sku ON public.lots USING btree (store_id, sku_id, id)`.
- Index `ix_lots_store_version` uses `CREATE INDEX ix_lots_store_version ON public.lots USING btree (store_id, product_version_id)`.
- Index `lots_pkey` uses `CREATE UNIQUE INDEX lots_pkey ON public.lots USING btree (id)`.
- Index `uq_lot_allocation_scope` uses `CREATE UNIQUE INDEX uq_lot_allocation_scope ON public.lots USING btree (id, store_id, sku_id, product_version_id)`.
- Index `uq_lots_auth_scope` uses `CREATE UNIQUE INDEX uq_lots_auth_scope ON public.lots USING btree (id, store_id, product_version_id)`.
- Index `uq_lots_id_store` uses `CREATE UNIQUE INDEX uq_lots_id_store ON public.lots USING btree (id, store_id)`.
- Index `uq_lots_receipt_line` uses `CREATE UNIQUE INDEX uq_lots_receipt_line ON public.lots USING btree (stock_receipt_id, line_number)`.

### `reservation_allocations`

Reservation allocations. Owned by `inventory`. Related migrations `0012`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `line_id` | `UUID` | no | ? | FK | Internal |
| `store_id` | `UUID` | no | ? | FK | Internal |
| `sku_id` | `UUID` | no | ? | FK | Internal |
| `product_version_id` | `UUID` | no | ? | FK | Internal |
| `lot_id` | `UUID` | no | ? | FK | Internal |
| `bin_id` | `UUID` | no | ? | FK | Internal |
| `allocated` | `INTEGER` | no | ? | ? | Internal |
| `released` | `INTEGER` | no | `0` | ? | Internal |
| `picked` | `INTEGER` | no | `0` | ? | Internal |
| `movement_id` | `UUID` | no | ? | FK | Internal |
| `created_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |

- Constraint `ck_reservation_allocation_units` uses `CHECK (((allocated > 0) AND (released >= 0) AND (picked >= 0) AND ((released + picked) <= allocated)))`.
- Constraint `reservation_allocations_line_id_store_id_sku_id_product_ve_fkey` uses `FOREIGN KEY (line_id, store_id, sku_id, product_version_id) REFERENCES reservation_lines(id, store_id, sku_id, product_version_id)`.
- Constraint `reservation_allocations_lot_id_bin_id_store_id_fkey` uses `FOREIGN KEY (lot_id, bin_id, store_id) REFERENCES lot_bin_balances(lot_id, bin_id, store_id)`.
- Constraint `reservation_allocations_lot_id_store_id_sku_id_product_ver_fkey` uses `FOREIGN KEY (lot_id, store_id, sku_id, product_version_id) REFERENCES lots(id, store_id, sku_id, product_version_id)`.
- Constraint `reservation_allocations_movement_id_fkey` uses `FOREIGN KEY (movement_id) REFERENCES stock_movements(id)`.
- Constraint `reservation_allocations_pkey` uses `PRIMARY KEY (id)`.
- Index `ix_reservation_allocation_line` uses `CREATE INDEX ix_reservation_allocation_line ON public.reservation_allocations USING btree (line_id)`.
- Index `ix_reserved_lot_bin` uses `CREATE INDEX ix_reserved_lot_bin ON public.reservation_allocations USING btree (lot_id, bin_id) WHERE (allocated > (released + picked))`.
- Index `reservation_allocations_pkey` uses `CREATE UNIQUE INDEX reservation_allocations_pkey ON public.reservation_allocations USING btree (id)`.
- Mutability guard `CREATE TRIGGER commerce_no_truncate BEFORE TRUNCATE ON reservation_allocations FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()`.
- Mutability guard `CREATE TRIGGER commerce_snapshot_immutable BEFORE DELETE OR UPDATE ON reservation_allocations FOR EACH ROW EXECUTE FUNCTION protect_commerce_snapshot('released', 'picked')`.

### `reservation_lines`

Reservation lines. Owned by `inventory`. Related migrations `0012`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `reservation_id` | `UUID` | no | ? | FK | Internal |
| `order_item_id` | `UUID` | no | ? | FK | Internal |
| `order_id` | `UUID` | no | ? | FK | Internal |
| `store_id` | `UUID` | no | ? | FK | Internal |
| `sku_id` | `UUID` | no | ? | FK | Internal |
| `product_version_id` | `UUID` | no | ? | FK | Internal |
| `quantity` | `INTEGER` | no | ? | ? | Internal |

- Constraint `ck_reservation_line_units` uses `CHECK ((quantity > 0))`.
- Constraint `reservation_lines_order_item_id_order_id_store_id_sku_id_p_fkey` uses `FOREIGN KEY (order_item_id, order_id, store_id, sku_id, product_version_id) REFERENCES order_items(id, order_id, store_id, sku_id, product_version_id)`.
- Constraint `reservation_lines_reservation_id_order_id_store_id_fkey` uses `FOREIGN KEY (reservation_id, order_id, store_id) REFERENCES reservations(id, order_id, store_id)`.
- Constraint `reservation_lines_pkey` uses `PRIMARY KEY (id)`.
- Constraint `uq_reservation_line_item` uses `UNIQUE (reservation_id, order_item_id)`.
- Constraint `uq_reservation_line_scope` uses `UNIQUE (id, store_id, sku_id, product_version_id)`.
- Index `reservation_lines_pkey` uses `CREATE UNIQUE INDEX reservation_lines_pkey ON public.reservation_lines USING btree (id)`.
- Index `uq_reservation_line_item` uses `CREATE UNIQUE INDEX uq_reservation_line_item ON public.reservation_lines USING btree (reservation_id, order_item_id)`.
- Index `uq_reservation_line_scope` uses `CREATE UNIQUE INDEX uq_reservation_line_scope ON public.reservation_lines USING btree (id, store_id, sku_id, product_version_id)`.
- Mutability guard `CREATE TRIGGER commerce_append_only BEFORE DELETE OR UPDATE OR TRUNCATE ON reservation_lines FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()`.

### `reservations`

Reservations. Owned by `inventory`. Related migrations `0012`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `order_id` | `UUID` | no | ? | FK | Internal |
| `store_id` | `UUID` | no | ? | FK | Internal |
| `generation` | `INTEGER` | no | `1` | ? | Internal |
| `state` | `VARCHAR(12)` | no | `'ACTIVE'::character varying` | ? | Internal |
| `created_at` | `TIMESTAMP WITH TIME ZONE` | no | ? | ? | Internal |
| `expires_at` | `TIMESTAMP WITH TIME ZONE` | no | ? | ? | Internal |
| `closed_at` | `TIMESTAMP WITH TIME ZONE` | yes | ? | ? | Internal |

- Constraint `ck_reservation_state` uses `CHECK (((generation > 0) AND (expires_at > created_at) AND ((((state)::text = ANY ((ARRAY['ACTIVE'::character varying, 'FIRM'::character varying])::text[])) AND (closed_at IS NULL)) OR (((state)::text = ANY ((ARRAY['RELEASED'::character varying, 'EXPIRED'::character varying, 'CLOSED'::character varying])::text[])) AND (closed_at IS NOT NULL)))))`.
- Constraint `reservations_order_id_store_id_fkey` uses `FOREIGN KEY (order_id, store_id) REFERENCES orders(id, store_id)`.
- Constraint `reservations_pkey` uses `PRIMARY KEY (id)`.
- Constraint `uq_reservation_generation` uses `UNIQUE (order_id, generation)`.
- Constraint `uq_reservation_scope` uses `UNIQUE (id, order_id, store_id)`.
- Index `reservations_pkey` uses `CREATE UNIQUE INDEX reservations_pkey ON public.reservations USING btree (id)`.
- Index `uq_live_reservation_order` uses `CREATE UNIQUE INDEX uq_live_reservation_order ON public.reservations USING btree (order_id) WHERE ((state)::text = ANY ((ARRAY['ACTIVE'::character varying, 'FIRM'::character varying])::text[]))`.
- Index `uq_reservation_generation` uses `CREATE UNIQUE INDEX uq_reservation_generation ON public.reservations USING btree (order_id, generation)`.
- Index `uq_reservation_scope` uses `CREATE UNIQUE INDEX uq_reservation_scope ON public.reservations USING btree (id, order_id, store_id)`.
- Mutability guard `CREATE TRIGGER commerce_no_truncate BEFORE TRUNCATE ON reservations FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()`.
- Mutability guard `CREATE TRIGGER commerce_snapshot_immutable BEFORE DELETE OR UPDATE ON reservations FOR EACH ROW EXECUTE FUNCTION protect_commerce_snapshot('state', 'closed_at')`.

### `stock_count_lines`

Stock count lines. Owned by `inventory`. Related migrations `0010`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `session_id` | `UUID` | no | ? | FK | Internal |
| `store_id` | `UUID` | no | ? | FK | Internal |
| `lot_id` | `UUID` | no | ? | FK | Internal |
| `bin_id` | `UUID` | no | ? | FK | Internal |
| `revision` | `BIGINT` | no | ? | ? | Internal |
| `expected` | `BIGINT` | no | ? | ? | Internal |
| `observed` | `BIGINT` | yes | ? | ? | Internal |
| `discrepancy` | `BIGINT` | yes | ? | ? | Internal |
| `evidence_id` | `UUID` | yes | ? | FK | Internal |
| `remarks` | `VARCHAR(500)` | yes | ? | ? | Internal |
| `observed_at` | `TIMESTAMP WITH TIME ZONE` | yes | ? | ? | Internal |

- Constraint `ck_count_line_discrepancy` uses `CHECK ((((observed IS NULL) AND (discrepancy IS NULL)) OR (discrepancy = (observed - expected))))`.
- Constraint `ck_count_line_quantities` uses `CHECK (((expected >= 0) AND ((observed IS NULL) OR (observed >= 0)) AND (revision >= 1)))`.
- Constraint `stock_count_lines_evidence_id_store_id_fkey` uses `FOREIGN KEY (evidence_id, store_id) REFERENCES evidence_objects(id, store_id)`.
- Constraint `stock_count_lines_lot_id_bin_id_store_id_fkey` uses `FOREIGN KEY (lot_id, bin_id, store_id) REFERENCES lot_bin_balances(lot_id, bin_id, store_id)`.
- Constraint `stock_count_lines_session_id_store_id_fkey` uses `FOREIGN KEY (session_id, store_id) REFERENCES stock_count_sessions(id, store_id)`.
- Constraint `stock_count_lines_pkey` uses `PRIMARY KEY (id)`.
- Constraint `uq_count_line_location` uses `UNIQUE (session_id, lot_id, bin_id)`.
- Constraint `uq_count_line_scope` uses `UNIQUE (id, store_id, lot_id, bin_id)`.
- Index `stock_count_lines_pkey` uses `CREATE UNIQUE INDEX stock_count_lines_pkey ON public.stock_count_lines USING btree (id)`.
- Index `uq_count_line_location` uses `CREATE UNIQUE INDEX uq_count_line_location ON public.stock_count_lines USING btree (session_id, lot_id, bin_id)`.
- Index `uq_count_line_scope` uses `CREATE UNIQUE INDEX uq_count_line_scope ON public.stock_count_lines USING btree (id, store_id, lot_id, bin_id)`.
- Mutability guard `CREATE TRIGGER count_observation_immutable BEFORE DELETE OR UPDATE ON stock_count_lines FOR EACH ROW EXECUTE FUNCTION protect_count_observation()`.
- Mutability guard `CREATE TRIGGER count_observation_no_truncate BEFORE TRUNCATE ON stock_count_lines FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()`.

### `stock_count_sessions`

Stock count sessions. Owned by `inventory`. Related migrations `0010`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `store_id` | `UUID` | no | ? | FK | Internal |
| `counter_id` | `UUID` | no | ? | FK | Internal |
| `recount_of_id` | `UUID` | yes | ? | FK | Internal |
| `review_status` | `VARCHAR(20)` | yes | ? | ? | Internal |
| `reviewer_id` | `UUID` | yes | ? | FK | Internal |
| `review_reason` | `VARCHAR(500)` | yes | ? | ? | Internal |
| `created_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |
| `submitted_at` | `TIMESTAMP WITH TIME ZONE` | yes | ? | ? | Internal |
| `reviewed_at` | `TIMESTAMP WITH TIME ZONE` | yes | ? | ? | Internal |

- Constraint `ck_count_session_state` uses `CHECK ((((submitted_at IS NULL) AND (review_status IS NULL)) OR ((submitted_at IS NOT NULL) AND (review_status IS NOT NULL) AND ((review_status)::text = ANY ((ARRAY['PENDING'::character varying, 'STALE'::character varying, 'REVIEWED'::character varying, 'RECOUNT_REQUIRED'::character varying])::text[])))))`.
- Constraint `stock_count_sessions_counter_id_fkey` uses `FOREIGN KEY (counter_id) REFERENCES users(id)`.
- Constraint `stock_count_sessions_recount_of_id_store_id_fkey` uses `FOREIGN KEY (recount_of_id, store_id) REFERENCES stock_count_sessions(id, store_id)`.
- Constraint `stock_count_sessions_reviewer_id_fkey` uses `FOREIGN KEY (reviewer_id) REFERENCES users(id)`.
- Constraint `stock_count_sessions_store_id_fkey` uses `FOREIGN KEY (store_id) REFERENCES stores(id)`.
- Constraint `stock_count_sessions_pkey` uses `PRIMARY KEY (id)`.
- Constraint `uq_count_sessions_scope` uses `UNIQUE (id, store_id)`.
- Index `ix_count_sessions_store_id` uses `CREATE INDEX ix_count_sessions_store_id ON public.stock_count_sessions USING btree (store_id, id)`.
- Index `stock_count_sessions_pkey` uses `CREATE UNIQUE INDEX stock_count_sessions_pkey ON public.stock_count_sessions USING btree (id)`.
- Index `uq_count_sessions_scope` uses `CREATE UNIQUE INDEX uq_count_sessions_scope ON public.stock_count_sessions USING btree (id, store_id)`.

### `stock_movement_details`

Stock movement details. Owned by `inventory`. Related migrations `0010`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `movement_id` | `UUID` | no | ? | PK, FK | Internal |
| `request_id` | `UUID` | no | ? | ? | Internal |
| `approval_actor_id` | `UUID` | yes | ? | FK | Internal |
| `before` | `JSONB` | no | ? | ? | Internal |
| `after` | `JSONB` | no | ? | ? | Internal |

- Constraint `stock_movement_details_approval_actor_id_fkey` uses `FOREIGN KEY (approval_actor_id) REFERENCES users(id)`.
- Constraint `stock_movement_details_movement_id_fkey` uses `FOREIGN KEY (movement_id) REFERENCES stock_movements(id)`.
- Constraint `stock_movement_details_pkey` uses `PRIMARY KEY (movement_id)`.
- Index `stock_movement_details_pkey` uses `CREATE UNIQUE INDEX stock_movement_details_pkey ON public.stock_movement_details USING btree (movement_id)`.
- Mutability guard `CREATE TRIGGER inventory_history_immutable BEFORE DELETE OR UPDATE OR TRUNCATE ON stock_movement_details FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()`.

### `stock_movements`

Append-only inventory bucket deltas. Owned by `inventory`. Related migrations `0006`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `lot_id` | `UUID` | no | ? | FK | Internal |
| `operation_id` | `UUID` | no | ? | ? | Internal |
| `sequence` | `INTEGER` | no | ? | ? | Internal |
| `actor_user_id` | `UUID` | yes | ? | FK | Internal |
| `kind` | `VARCHAR(32)` | no | ? | ? | Internal |
| `reason` | `VARCHAR(80)` | no | ? | ? | Internal |
| `occurred_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |
| `physical_delta` | `BIGINT` | no | `'0'::bigint` | ? | Internal |
| `sellable_delta` | `BIGINT` | no | `'0'::bigint` | ? | Internal |
| `reserved_delta` | `BIGINT` | no | `'0'::bigint` | ? | Internal |
| `picked_delta` | `BIGINT` | no | `'0'::bigint` | ? | Internal |
| `blocked_delta` | `BIGINT` | no | `'0'::bigint` | ? | Internal |

- Constraint `ck_stock_movement_deltas` uses `CHECK ((physical_delta = ((sellable_delta + picked_delta) + blocked_delta)))`.
- Constraint `stock_movements_actor_user_id_fkey` uses `FOREIGN KEY (actor_user_id) REFERENCES users(id)`.
- Constraint `stock_movements_lot_id_fkey` uses `FOREIGN KEY (lot_id) REFERENCES lots(id)`.
- Constraint `stock_movements_pkey` uses `PRIMARY KEY (id)`.
- Constraint `uq_stock_movements_operation_sequence` uses `UNIQUE (operation_id, sequence)`.
- Index `ix_stock_movements_lot_id` uses `CREATE INDEX ix_stock_movements_lot_id ON public.stock_movements USING btree (lot_id)`.
- Index `stock_movements_pkey` uses `CREATE UNIQUE INDEX stock_movements_pkey ON public.stock_movements USING btree (id)`.
- Index `uq_stock_movements_operation_sequence` uses `CREATE UNIQUE INDEX uq_stock_movements_operation_sequence ON public.stock_movements USING btree (operation_id, sequence)`.
- Mutability guard `CREATE TRIGGER stock_movements_append_only BEFORE DELETE OR UPDATE OR TRUNCATE ON stock_movements FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()`.

### `stock_receipts`

Stock receipts. Owned by `inventory`. Related migrations `0006`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `store_id` | `UUID` | no | ? | FK | Internal |
| `supplier_id` | `UUID` | no | ? | FK | Internal |
| `received_by` | `UUID` | no | ? | FK | Internal |
| `supplier_invoice_ref` | `VARCHAR(120)` | yes | ? | ? | Internal |
| `client_event_id` | `UUID` | no | ? | ? | Internal |
| `request_fingerprint` | `VARCHAR(64)` | no | ? | ? | Internal |
| `received_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |

- Constraint `stock_receipts_received_by_fkey` uses `FOREIGN KEY (received_by) REFERENCES users(id)`.
- Constraint `stock_receipts_store_id_fkey` uses `FOREIGN KEY (store_id) REFERENCES stores(id)`.
- Constraint `stock_receipts_supplier_id_fkey` uses `FOREIGN KEY (supplier_id) REFERENCES suppliers(id)`.
- Constraint `stock_receipts_pkey` uses `PRIMARY KEY (id)`.
- Constraint `uq_stock_receipts_client_event` uses `UNIQUE (store_id, client_event_id)`.
- Constraint `uq_stock_receipts_id_store` uses `UNIQUE (id, store_id)`.
- Index `stock_receipts_pkey` uses `CREATE UNIQUE INDEX stock_receipts_pkey ON public.stock_receipts USING btree (id)`.
- Index `uq_stock_receipts_client_event` uses `CREATE UNIQUE INDEX uq_stock_receipts_client_event ON public.stock_receipts USING btree (store_id, client_event_id)`.
- Index `uq_stock_receipts_id_store` uses `CREATE UNIQUE INDEX uq_stock_receipts_id_store ON public.stock_receipts USING btree (id, store_id)`.

### `store_inventory`

Store inventory. Owned by `inventory`. Related migrations `0006`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `store_id` | `UUID` | no | ? | PK, FK | Internal |
| `sku_id` | `UUID` | no | ? | PK, FK | Internal |
| `version` | `BIGINT` | no | `'1'::bigint` | ? | Internal |
| `physical_on_hand` | `BIGINT` | no | `'0'::bigint` | ? | Internal |
| `sellable_on_hand` | `BIGINT` | no | `'0'::bigint` | ? | Internal |
| `reserved` | `BIGINT` | no | `'0'::bigint` | ? | Internal |
| `picked_for_orders` | `BIGINT` | no | `'0'::bigint` | ? | Internal |
| `blocked_on_hand` | `BIGINT` | no | `'0'::bigint` | ? | Internal |

- Constraint `ck_store_inventory_buckets` uses `CHECK (((physical_on_hand = ((sellable_on_hand + picked_for_orders) + blocked_on_hand)) AND (blocked_on_hand >= 0) AND (picked_for_orders >= 0) AND (reserved >= 0) AND (reserved <= sellable_on_hand)))`.
- Constraint `store_inventory_sku_id_fkey` uses `FOREIGN KEY (sku_id) REFERENCES skus(id)`.
- Constraint `store_inventory_store_id_fkey` uses `FOREIGN KEY (store_id) REFERENCES stores(id)`.
- Constraint `store_inventory_pkey` uses `PRIMARY KEY (store_id, sku_id)`.
- Index `store_inventory_pkey` uses `CREATE UNIQUE INDEX store_inventory_pkey ON public.store_inventory USING btree (store_id, sku_id)`.

## Commerce and payments

### `assisted_order_sessions`

Assisted order sessions. Owned by `assisted_orders`. Related migrations `0014`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `customer_id` | `UUID` | no | ? | FK | Internal |
| `agent_id` | `UUID` | no | ? | FK | Internal |
| `store_id` | `UUID` | no | ? | FK | Internal |
| `cart_id` | `UUID` | yes | ? | FK | Internal |
| `quote_id` | `UUID` | yes | ? | FK | Internal |
| `order_id` | `UUID` | yes | ? | FK | Internal |
| `call_ref` | `VARCHAR(80)` | yes | ? | ? | Internal |
| `consented_at` | `TIMESTAMP WITH TIME ZONE` | yes | ? | ? | Internal |
| `confirmed_at` | `TIMESTAMP WITH TIME ZONE` | yes | ? | ? | Internal |
| `created_at` | `TIMESTAMP WITH TIME ZONE` | no | ? | ? | Internal |
| `expires_at` | `TIMESTAMP WITH TIME ZONE` | no | ? | ? | Internal |

- Constraint `ck_assisted_consent_context` uses `CHECK (((consented_at IS NULL) = (call_ref IS NULL)))`.
- Constraint `ck_assisted_order_confirmation` uses `CHECK ((((order_id IS NULL) = (confirmed_at IS NULL)) AND ((order_id IS NULL) OR ((consented_at IS NOT NULL) AND (quote_id IS NOT NULL)))))`.
- Constraint `ck_assisted_session_expiry` uses `CHECK ((expires_at > created_at))`.
- Constraint `assisted_order_sessions_agent_id_fkey` uses `FOREIGN KEY (agent_id) REFERENCES users(id)`.
- Constraint `assisted_order_sessions_cart_id_customer_id_fkey` uses `FOREIGN KEY (cart_id, customer_id) REFERENCES carts(id, customer_id)`.
- Constraint `assisted_order_sessions_customer_id_fkey` uses `FOREIGN KEY (customer_id) REFERENCES customer_profiles(user_id)`.
- Constraint `assisted_order_sessions_order_id_store_id_fkey` uses `FOREIGN KEY (order_id, store_id) REFERENCES orders(id, store_id)`.
- Constraint `assisted_order_sessions_quote_id_fkey` uses `FOREIGN KEY (quote_id) REFERENCES checkout_quotes(id)`.
- Constraint `assisted_order_sessions_store_id_fkey` uses `FOREIGN KEY (store_id) REFERENCES stores(id)`.
- Constraint `assisted_order_sessions_pkey` uses `PRIMARY KEY (id)`.
- Constraint `assisted_order_sessions_order_id_key` uses `UNIQUE (order_id)`.
- Index `assisted_order_sessions_order_id_key` uses `CREATE UNIQUE INDEX assisted_order_sessions_order_id_key ON public.assisted_order_sessions USING btree (order_id)`.
- Index `assisted_order_sessions_pkey` uses `CREATE UNIQUE INDEX assisted_order_sessions_pkey ON public.assisted_order_sessions USING btree (id)`.
- Mutability guard `CREATE TRIGGER assisted_no_truncate BEFORE TRUNCATE ON assisted_order_sessions FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()`.
- Mutability guard `CREATE TRIGGER assisted_snapshot_immutable BEFORE DELETE OR UPDATE ON assisted_order_sessions FOR EACH ROW EXECUTE FUNCTION protect_commerce_snapshot('cart_id', 'quote_id', 'order_id', 'call_ref', 'consented_at', 'confirmed_at')`.

### `assisted_payment_messages`

Assisted payment messages. Owned by `assisted_orders`. Related migrations `0014`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `order_id` | `UUID` | no | ? | PK, FK | Internal |
| `session_id` | `UUID` | no | ? | FK | Internal |
| `state` | `VARCHAR(12)` | no | `'QUEUED'::character varying` | ? | Internal |
| `claimed_at` | `TIMESTAMP WITH TIME ZONE` | yes | ? | ? | Internal |
| `attempt_id` | `UUID` | yes | ? | FK | Internal |
| `sent_at` | `TIMESTAMP WITH TIME ZONE` | yes | ? | ? | Internal |
| `created_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |
| `expires_at` | `TIMESTAMP WITH TIME ZONE` | no | ? | ? | Internal |

- Constraint `ck_assisted_payment_message_state` uses `CHECK (((state)::text = ANY ((ARRAY['QUEUED'::character varying, 'SENT'::character varying, 'EXPIRED'::character varying, 'REVIEW'::character varying])::text[])))`.
- Constraint `assisted_payment_messages_attempt_id_fkey` uses `FOREIGN KEY (attempt_id) REFERENCES payment_attempts(id)`.
- Constraint `assisted_payment_messages_order_id_fkey` uses `FOREIGN KEY (order_id) REFERENCES orders(id)`.
- Constraint `assisted_payment_messages_session_id_fkey` uses `FOREIGN KEY (session_id) REFERENCES assisted_order_sessions(id)`.
- Constraint `assisted_payment_messages_pkey` uses `PRIMARY KEY (order_id)`.
- Constraint `assisted_payment_messages_session_id_key` uses `UNIQUE (session_id)`.
- Index `assisted_payment_messages_pkey` uses `CREATE UNIQUE INDEX assisted_payment_messages_pkey ON public.assisted_payment_messages USING btree (order_id)`.
- Index `assisted_payment_messages_session_id_key` uses `CREATE UNIQUE INDEX assisted_payment_messages_session_id_key ON public.assisted_payment_messages USING btree (session_id)`.
- Mutability guard `CREATE TRIGGER assisted_no_truncate BEFORE TRUNCATE ON assisted_payment_messages FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()`.
- Mutability guard `CREATE TRIGGER assisted_snapshot_immutable BEFORE DELETE OR UPDATE ON assisted_payment_messages FOR EACH ROW EXECUTE FUNCTION protect_commerce_snapshot('state', 'claimed_at', 'attempt_id', 'sent_at')`.

### `cart_items`

Cart items. Owned by `orders`. Related migrations `0012`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `cart_id` | `UUID` | no | ? | PK, FK | Internal |
| `sku_id` | `UUID` | no | ? | PK, FK | Internal |
| `quantity` | `INTEGER` | no | ? | ? | Internal |
| `advisory_price_paise` | `BIGINT` | no | ? | ? | Financial |

- Constraint `ck_cart_items_quantity` uses `CHECK ((((quantity >= 1) AND (quantity <= 99)) AND (advisory_price_paise >= 0)))`.
- Constraint `cart_items_cart_id_fkey` uses `FOREIGN KEY (cart_id) REFERENCES carts(id)`.
- Constraint `cart_items_sku_id_fkey` uses `FOREIGN KEY (sku_id) REFERENCES skus(id)`.
- Constraint `cart_items_pkey` uses `PRIMARY KEY (cart_id, sku_id)`.
- Index `cart_items_pkey` uses `CREATE UNIQUE INDEX cart_items_pkey ON public.cart_items USING btree (cart_id, sku_id)`.

### `carts`

Carts. Owned by `orders`. Related migrations `0012`, `0014`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `customer_id` | `UUID` | no | ? | FK | Internal |
| `store_id` | `UUID` | no | ? | FK | Internal |
| `address_id` | `UUID` | no | ? | FK | Personal or restricted operational data |
| `status` | `VARCHAR(16)` | no | `'ACTIVE'::character varying` | ? | Internal |
| `revision` | `INTEGER` | no | `1` | ? | Internal |
| `created_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |
| `updated_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |
| `channel` | `VARCHAR(8)` | no | `'APP'::character varying` | ? | Internal |

- Constraint `ck_cart_state` uses `CHECK (((revision > 0) AND ((status)::text = ANY ((ARRAY['ACTIVE'::character varying, 'CHECKED_OUT'::character varying])::text[])) AND ((channel)::text = ANY ((ARRAY['APP'::character varying, 'PHONE'::character varying])::text[]))))`.
- Constraint `carts_address_id_customer_id_fkey` uses `FOREIGN KEY (address_id, customer_id) REFERENCES customer_addresses(id, customer_id)`.
- Constraint `carts_customer_id_fkey` uses `FOREIGN KEY (customer_id) REFERENCES customer_profiles(user_id)`.
- Constraint `carts_store_id_fkey` uses `FOREIGN KEY (store_id) REFERENCES stores(id)`.
- Constraint `carts_pkey` uses `PRIMARY KEY (id)`.
- Constraint `uq_cart_owner` uses `UNIQUE (id, customer_id)`.
- Index `carts_pkey` uses `CREATE UNIQUE INDEX carts_pkey ON public.carts USING btree (id)`.
- Index `uq_active_customer_cart` uses `CREATE UNIQUE INDEX uq_active_customer_cart ON public.carts USING btree (customer_id) WHERE (((status)::text = 'ACTIVE'::text) AND ((channel)::text = 'APP'::text))`.
- Index `uq_cart_owner` uses `CREATE UNIQUE INDEX uq_cart_owner ON public.carts USING btree (id, customer_id)`.

### `checkout_quotes`

Checkout quotes. Owned by `orders`. Related migrations `0012`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `customer_id` | `UUID` | no | ? | FK | Internal |
| `cart_id` | `UUID` | no | ? | FK | Internal |
| `cart_revision` | `INTEGER` | no | ? | ? | Internal |
| `address_id` | `UUID` | no | ? | FK | Personal or restricted operational data |
| `address_revision` | `INTEGER` | no | ? | ? | Personal or restricted operational data |
| `store_id` | `UUID` | no | ? | FK | Internal |
| `service_area_id` | `UUID` | no | ? | FK | Internal |
| `capacity_policy_id` | `UUID` | no | ? | FK | Internal |
| `window_start` | `TIMESTAMP WITH TIME ZONE` | no | ? | ? | Internal |
| `window_end` | `TIMESTAMP WITH TIME ZONE` | no | ? | ? | Internal |
| `snapshot` | `JSONB` | no | ? | ? | Internal |
| `created_at` | `TIMESTAMP WITH TIME ZONE` | no | ? | ? | Internal |
| `expires_at` | `TIMESTAMP WITH TIME ZONE` | no | ? | ? | Internal |
| `merchandise_paise` | `BIGINT` | no | ? | ? | Financial |
| `delivery_fee_paise` | `BIGINT` | no | ? | ? | Financial |
| `tax_paise` | `BIGINT` | no | ? | ? | Financial |
| `tax_added_paise` | `BIGINT` | no | ? | ? | Financial |
| `payable_paise` | `BIGINT` | no | ? | ? | Financial |

- Constraint `ck_checkout_quote_amounts` uses `CHECK (((merchandise_paise >= 0) AND (delivery_fee_paise >= 0) AND (tax_added_paise >= 0) AND (tax_paise >= tax_added_paise) AND (payable_paise = ((merchandise_paise + delivery_fee_paise) + tax_added_paise))))`.
- Constraint `ck_checkout_quote_bounds` uses `CHECK (((cart_revision > 0) AND (address_revision > 0) AND (created_at < expires_at) AND (window_start < window_end)))`.
- Constraint `checkout_quotes_address_id_customer_id_fkey` uses `FOREIGN KEY (address_id, customer_id) REFERENCES customer_addresses(id, customer_id)`.
- Constraint `checkout_quotes_capacity_policy_id_fkey` uses `FOREIGN KEY (capacity_policy_id) REFERENCES capacity_policies(id)`.
- Constraint `checkout_quotes_cart_id_customer_id_fkey` uses `FOREIGN KEY (cart_id, customer_id) REFERENCES carts(id, customer_id)`.
- Constraint `checkout_quotes_store_id_service_area_id_fkey` uses `FOREIGN KEY (store_id, service_area_id) REFERENCES store_service_areas(store_id, service_area_id)`.
- Constraint `checkout_quotes_pkey` uses `PRIMARY KEY (id)`.
- Constraint `uq_quote_scope` uses `UNIQUE (id, customer_id, store_id, service_area_id)`.
- Index `checkout_quotes_pkey` uses `CREATE UNIQUE INDEX checkout_quotes_pkey ON public.checkout_quotes USING btree (id)`.
- Index `ix_checkout_quotes_owner` uses `CREATE INDEX ix_checkout_quotes_owner ON public.checkout_quotes USING btree (customer_id, id)`.
- Index `uq_quote_scope` uses `CREATE UNIQUE INDEX uq_quote_scope ON public.checkout_quotes USING btree (id, customer_id, store_id, service_area_id)`.
- Mutability guard `CREATE TRIGGER commerce_append_only BEFORE DELETE OR UPDATE OR TRUNCATE ON checkout_quotes FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()`.

### `order_door_collections`

Order door collections. Owned by `assisted_orders`. Related migrations `0014`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `order_id` | `UUID` | no | ? | PK, FK | Internal |
| `authorized_by` | `UUID` | no | ? | FK | Internal |
| `amount_paise` | `BIGINT` | no | ? | ? | Financial |
| `state` | `VARCHAR(20)` | no | `'COLLECTION_DUE'::character varying` | ? | Internal |
| `authorized_at` | `TIMESTAMP WITH TIME ZONE` | no | ? | ? | Internal |
| `due_at` | `TIMESTAMP WITH TIME ZONE` | no | ? | ? | Internal |

- Constraint `ck_door_collection_amount` uses `CHECK ((amount_paise > 0))`.
- Constraint `ck_door_collection_state` uses `CHECK (((state)::text = ANY ((ARRAY['COLLECTION_DUE'::character varying, 'COLLECTION_FAILED'::character varying, 'PAID'::character varying, 'VOIDED'::character varying])::text[])))`.
- Constraint `order_door_collections_authorized_by_fkey` uses `FOREIGN KEY (authorized_by) REFERENCES users(id)`.
- Constraint `order_door_collections_order_id_fkey` uses `FOREIGN KEY (order_id) REFERENCES orders(id)`.
- Constraint `order_door_collections_pkey` uses `PRIMARY KEY (order_id)`.
- Index `ix_order_door_collections_due_at` uses `CREATE INDEX ix_order_door_collections_due_at ON public.order_door_collections USING btree (due_at)`.
- Index `order_door_collections_pkey` uses `CREATE UNIQUE INDEX order_door_collections_pkey ON public.order_door_collections USING btree (order_id)`.
- Mutability guard `CREATE TRIGGER assisted_no_truncate BEFORE TRUNCATE ON order_door_collections FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()`.
- Mutability guard `CREATE TRIGGER assisted_snapshot_immutable BEFORE DELETE OR UPDATE ON order_door_collections FOR EACH ROW EXECUTE FUNCTION protect_commerce_snapshot('state')`.

### `order_exceptions`

Order exceptions. Owned by `orders`. Related migrations `0012`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `order_id` | `UUID` | no | ? | FK | Internal |
| `store_id` | `UUID` | no | ? | FK | Internal |
| `code` | `VARCHAR(48)` | no | ? | ? | Internal |
| `short_units` | `INTEGER` | yes | ? | ? | Internal |
| `resource_id` | `UUID` | no | ? | ? | Internal |
| `request_id` | `UUID` | no | ? | ? | Internal |
| `created_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |

- Constraint `ck_order_exception_short_units` uses `CHECK ((short_units > 0))`.
- Constraint `order_exceptions_order_id_store_id_fkey` uses `FOREIGN KEY (order_id, store_id) REFERENCES orders(id, store_id)`.
- Constraint `order_exceptions_pkey` uses `PRIMARY KEY (id)`.
- Constraint `uq_order_exception_scope` uses `UNIQUE (order_id, code, resource_id)`.
- Index `ix_order_exceptions_store` uses `CREATE INDEX ix_order_exceptions_store ON public.order_exceptions USING btree (store_id, id)`.
- Index `order_exceptions_pkey` uses `CREATE UNIQUE INDEX order_exceptions_pkey ON public.order_exceptions USING btree (id)`.
- Index `uq_order_exception_scope` uses `CREATE UNIQUE INDEX uq_order_exception_scope ON public.order_exceptions USING btree (order_id, code, resource_id)`.
- Mutability guard `CREATE TRIGGER commerce_append_only BEFORE DELETE OR UPDATE OR TRUNCATE ON order_exceptions FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()`.

### `order_items`

Order items. Owned by `orders`. Related migrations `0012`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `order_id` | `UUID` | no | ? | FK | Internal |
| `store_id` | `UUID` | no | ? | FK | Internal |
| `sku_id` | `UUID` | no | ? | FK | Internal |
| `product_version_id` | `UUID` | no | ? | FK | Internal |
| `label_version_id` | `UUID` | no | ? | FK | Internal |
| `price_version_id` | `UUID` | no | ? | FK | Internal |
| `name` | `VARCHAR(200)` | no | ? | ? | Internal |
| `quantity` | `INTEGER` | no | ? | ? | Internal |
| `cancelled_quantity` | `INTEGER` | no | `0` | ? | Internal |
| `fulfilled_quantity` | `INTEGER` | no | `0` | ? | Internal |
| `unit_price_paise` | `BIGINT` | no | ? | ? | Financial |
| `mrp_paise` | `BIGINT` | no | ? | ? | Financial |
| `gross_paise` | `BIGINT` | no | ? | ? | Financial |
| `tax_snapshot` | `JSONB` | no | ? | ? | Internal |

- Constraint `ck_order_item_amounts` uses `CHECK (((unit_price_paise >= 0) AND (unit_price_paise <= mrp_paise) AND (gross_paise >= 0)))`.
- Constraint `ck_order_item_quantity` uses `CHECK (((quantity > 0) AND (cancelled_quantity >= 0) AND (fulfilled_quantity >= 0) AND ((cancelled_quantity + fulfilled_quantity) <= quantity)))`.
- Constraint `order_items_label_version_id_sku_id_fkey` uses `FOREIGN KEY (label_version_id, sku_id) REFERENCES product_label_versions(id, sku_id)`.
- Constraint `order_items_order_id_store_id_fkey` uses `FOREIGN KEY (order_id, store_id) REFERENCES orders(id, store_id)`.
- Constraint `order_items_price_version_id_fkey` uses `FOREIGN KEY (price_version_id) REFERENCES store_price_versions(id)`.
- Constraint `order_items_product_version_id_sku_id_fkey` uses `FOREIGN KEY (product_version_id, sku_id) REFERENCES product_versions(id, sku_id)`.
- Constraint `order_items_pkey` uses `PRIMARY KEY (id)`.
- Constraint `uq_order_item_scope` uses `UNIQUE (id, order_id, store_id, sku_id, product_version_id)`.
- Constraint `uq_order_item_sku` uses `UNIQUE (order_id, sku_id)`.
- Index `order_items_pkey` uses `CREATE UNIQUE INDEX order_items_pkey ON public.order_items USING btree (id)`.
- Index `uq_order_item_scope` uses `CREATE UNIQUE INDEX uq_order_item_scope ON public.order_items USING btree (id, order_id, store_id, sku_id, product_version_id)`.
- Index `uq_order_item_sku` uses `CREATE UNIQUE INDEX uq_order_item_sku ON public.order_items USING btree (order_id, sku_id)`.
- Mutability guard `CREATE TRIGGER commerce_no_truncate BEFORE TRUNCATE ON order_items FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()`.
- Mutability guard `CREATE TRIGGER commerce_snapshot_immutable BEFORE DELETE OR UPDATE ON order_items FOR EACH ROW EXECUTE FUNCTION protect_commerce_snapshot('cancelled_quantity', 'fulfilled_quantity')`.

### `order_state_history`

Order state history. Owned by `orders`. Related migrations `0012`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `order_id` | `UUID` | no | ? | FK | Internal |
| `revision` | `INTEGER` | no | ? | ? | Internal |
| `from_status` | `VARCHAR(24)` | yes | ? | ? | Internal |
| `to_status` | `VARCHAR(24)` | no | ? | ? | Internal |
| `reason` | `VARCHAR(80)` | no | ? | ? | Internal |
| `actor_id` | `UUID` | yes | ? | FK | Internal |
| `request_id` | `UUID` | no | ? | ? | Internal |
| `created_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |

- Constraint `ck_order_history_state` uses `CHECK ((((to_status)::text = ANY ((ARRAY['PENDING_PAYMENT'::character varying, 'PAYMENT_EXPIRED'::character varying, 'CANCELLED'::character varying, 'CONFIRMED'::character varying, 'PICKING'::character varying, 'PACKED'::character varying, 'CANCEL_REQUESTED'::character varying, 'OUT_FOR_DELIVERY'::character varying, 'DELIVERED'::character varying, 'DELIVERY_FAILED'::character varying, 'RETURN_RECEIVED'::character varying, 'CLOSED_FAILED'::character varying])::text[])) AND (revision > 0)))`.
- Constraint `order_state_history_actor_id_fkey` uses `FOREIGN KEY (actor_id) REFERENCES users(id)`.
- Constraint `order_state_history_order_id_fkey` uses `FOREIGN KEY (order_id) REFERENCES orders(id)`.
- Constraint `order_state_history_pkey` uses `PRIMARY KEY (id)`.
- Constraint `uq_order_history_revision` uses `UNIQUE (order_id, revision)`.
- Index `order_state_history_pkey` uses `CREATE UNIQUE INDEX order_state_history_pkey ON public.order_state_history USING btree (id)`.
- Index `uq_order_history_revision` uses `CREATE UNIQUE INDEX uq_order_history_revision ON public.order_state_history USING btree (order_id, revision)`.
- Mutability guard `CREATE TRIGGER commerce_append_only BEFORE DELETE OR UPDATE OR TRUNCATE ON order_state_history FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()`.

### `orders`

Order identity, original amounts and the current operational state. Owned by `orders`. Related migrations `0012`, `0014`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `public_ref` | `VARCHAR(36)` | no | ? | ? | Internal |
| `customer_id` | `UUID` | no | ? | FK | Internal |
| `store_id` | `UUID` | no | ? | FK | Internal |
| `service_area_id` | `UUID` | no | ? | FK | Internal |
| `quote_id` | `UUID` | no | ? | FK | Internal |
| `channel` | `VARCHAR(8)` | no | `'APP'::character varying` | ? | Internal |
| `status` | `VARCHAR(24)` | no | `'PENDING_PAYMENT'::character varying` | ? | Internal |
| `revision` | `INTEGER` | no | `1` | ? | Internal |
| `safety_blocked` | `BOOLEAN` | no | `false` | ? | Internal |
| `address_snapshot` | `JSONB` | no | ? | ? | Personal or restricted operational data |
| `delivery_tax_snapshot` | `JSONB` | no | ? | ? | Internal |
| `window_start` | `TIMESTAMP WITH TIME ZONE` | no | ? | ? | Internal |
| `window_end` | `TIMESTAMP WITH TIME ZONE` | no | ? | ? | Internal |
| `reservation_deadline` | `TIMESTAMP WITH TIME ZONE` | no | ? | ? | Internal |
| `late_payment_until` | `TIMESTAMP WITH TIME ZONE` | no | ? | ? | Internal |
| `confirmed_at` | `TIMESTAMP WITH TIME ZONE` | yes | ? | ? | Internal |
| `created_at` | `TIMESTAMP WITH TIME ZONE` | no | ? | ? | Internal |
| `updated_at` | `TIMESTAMP WITH TIME ZONE` | no | ? | ? | Internal |
| `merchandise_paise` | `BIGINT` | no | ? | ? | Financial |
| `delivery_fee_paise` | `BIGINT` | no | ? | ? | Financial |
| `tax_paise` | `BIGINT` | no | ? | ? | Financial |
| `tax_added_paise` | `BIGINT` | no | ? | ? | Financial |
| `payable_paise` | `BIGINT` | no | ? | ? | Financial |

- Constraint `ck_orders_amounts` uses `CHECK (((merchandise_paise >= 0) AND (delivery_fee_paise >= 0) AND (tax_added_paise >= 0) AND (tax_paise >= tax_added_paise) AND (payable_paise = ((merchandise_paise + delivery_fee_paise) + tax_added_paise))))`.
- Constraint `ck_orders_bounds` uses `CHECK (((created_at < reservation_deadline) AND (window_start < window_end)))`.
- Constraint `ck_orders_state` uses `CHECK ((((status)::text = ANY ((ARRAY['PENDING_PAYMENT'::character varying, 'PAYMENT_EXPIRED'::character varying, 'CANCELLED'::character varying, 'CONFIRMED'::character varying, 'PICKING'::character varying, 'PACKED'::character varying, 'CANCEL_REQUESTED'::character varying, 'OUT_FOR_DELIVERY'::character varying, 'DELIVERED'::character varying, 'DELIVERY_FAILED'::character varying, 'RETURN_RECEIVED'::character varying, 'CLOSED_FAILED'::character varying])::text[])) AND (revision > 0) AND ((channel)::text = ANY ((ARRAY['APP'::character varying, 'PHONE'::character varying])::text[]))))`.
- Constraint `orders_quote_id_customer_id_store_id_service_area_id_fkey` uses `FOREIGN KEY (quote_id, customer_id, store_id, service_area_id) REFERENCES checkout_quotes(id, customer_id, store_id, service_area_id)`.
- Constraint `orders_pkey` uses `PRIMARY KEY (id)`.
- Constraint `orders_public_ref_key` uses `UNIQUE (public_ref)`.
- Constraint `uq_order_accepted_quote` uses `UNIQUE (quote_id)`.
- Constraint `uq_order_store` uses `UNIQUE (id, store_id)`.
- Index `ix_orders_customer_id` uses `CREATE INDEX ix_orders_customer_id ON public.orders USING btree (customer_id, id)`.
- Index `ix_orders_pending_deadline` uses `CREATE INDEX ix_orders_pending_deadline ON public.orders USING btree (reservation_deadline, id) WHERE ((status)::text = 'PENDING_PAYMENT'::text)`.
- Index `ix_orders_store_id` uses `CREATE INDEX ix_orders_store_id ON public.orders USING btree (store_id, id)`.
- Index `orders_pkey` uses `CREATE UNIQUE INDEX orders_pkey ON public.orders USING btree (id)`.
- Index `orders_public_ref_key` uses `CREATE UNIQUE INDEX orders_public_ref_key ON public.orders USING btree (public_ref)`.
- Index `uq_order_accepted_quote` uses `CREATE UNIQUE INDEX uq_order_accepted_quote ON public.orders USING btree (quote_id)`.
- Index `uq_order_store` uses `CREATE UNIQUE INDEX uq_order_store ON public.orders USING btree (id, store_id)`.
- Mutability guard `CREATE TRIGGER commerce_no_truncate BEFORE TRUNCATE ON orders FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()`.
- Mutability guard `CREATE TRIGGER commerce_snapshot_immutable BEFORE DELETE OR UPDATE ON orders FOR EACH ROW EXECUTE FUNCTION protect_commerce_snapshot('status', 'revision', 'safety_blocked', 'updated_at', 'confirmed_at')`.

### `payment_attempts`

Payment attempts. Owned by `payments`. Related migrations `0013`, `0015`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Financial |
| `order_id` | `UUID` | no | ? | FK | Financial |
| `request_id` | `UUID` | no | ? | ? | Financial |
| `provider` | `VARCHAR(24)` | no | ? | ? | Financial |
| `remote_link_id` | `VARCHAR(96)` | yes | ? | ? | Financial |
| `hosted_url` | `VARCHAR(512)` | yes | ? | ? | Financial |
| `expires_at` | `TIMESTAMP WITH TIME ZONE` | no | ? | ? | Financial |
| `checked_at` | `TIMESTAMP WITH TIME ZONE` | yes | ? | ? | Financial |
| `created_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Financial |
| `state` | `VARCHAR(12)` | no | `'CREATING'::character varying` | ? | Financial |

- Constraint `ck_payment_attempt_state` uses `CHECK (((state)::text = ANY ((ARRAY['CREATING'::character varying, 'OPEN'::character varying, 'FAILED'::character varying, 'EXPIRED'::character varying, 'CAPTURED'::character varying])::text[])))`.
- Constraint `payment_attempts_order_id_fkey` uses `FOREIGN KEY (order_id) REFERENCES orders(id)`.
- Constraint `payment_attempts_pkey` uses `PRIMARY KEY (id)`.
- Constraint `uq_payment_attempt_provider_link` uses `UNIQUE (provider, remote_link_id)`.
- Constraint `uq_payment_attempt_request` uses `UNIQUE (order_id, request_id)`.
- Constraint `uq_payment_attempt_scope` uses `UNIQUE (id, provider, order_id)`.
- Index `payment_attempts_pkey` uses `CREATE UNIQUE INDEX payment_attempts_pkey ON public.payment_attempts USING btree (id)`.
- Index `uq_payment_attempt_provider_link` uses `CREATE UNIQUE INDEX uq_payment_attempt_provider_link ON public.payment_attempts USING btree (provider, remote_link_id)`.
- Index `uq_payment_attempt_request` uses `CREATE UNIQUE INDEX uq_payment_attempt_request ON public.payment_attempts USING btree (order_id, request_id)`.
- Index `uq_payment_attempt_scope` uses `CREATE UNIQUE INDEX uq_payment_attempt_scope ON public.payment_attempts USING btree (id, provider, order_id)`.
- Mutability guard `CREATE TRIGGER payments_immutable BEFORE DELETE OR UPDATE ON payment_attempts FOR EACH ROW EXECUTE FUNCTION protect_commerce_snapshot('remote_link_id', 'hosted_url', 'checked_at', 'state')`.
- Mutability guard `CREATE TRIGGER payments_no_truncate BEFORE TRUNCATE ON payment_attempts FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()`.

### `payment_captures`

Immutable verified payment-provider captures. Owned by `payments`. Related migrations `0013`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Financial |
| `attempt_id` | `UUID` | no | ? | FK | Financial |
| `order_id` | `UUID` | no | ? | FK | Financial |
| `provider` | `VARCHAR(24)` | no | ? | FK | Financial |
| `remote_payment_id` | `VARCHAR(96)` | no | ? | ? | Financial |
| `amount_paise` | `BIGINT` | no | ? | ? | Financial |
| `currency` | `VARCHAR(3)` | no | ? | ? | Financial |
| `outcome` | `VARCHAR(64)` | no | ? | ? | Financial |
| `recorded_at` | `TIMESTAMP WITH TIME ZONE` | no | ? | ? | Financial |

- Constraint `ck_payment_capture_amount` uses `CHECK ((amount_paise > 0))`.
- Constraint `payment_captures_attempt_id_provider_order_id_fkey` uses `FOREIGN KEY (attempt_id, provider, order_id) REFERENCES payment_attempts(id, provider, order_id)`.
- Constraint `payment_captures_pkey` uses `PRIMARY KEY (id)`.
- Constraint `uq_payment_provider_capture` uses `UNIQUE (provider, remote_payment_id)`.
- Index `payment_captures_pkey` uses `CREATE UNIQUE INDEX payment_captures_pkey ON public.payment_captures USING btree (id)`.
- Index `uq_confirming_capture` uses `CREATE UNIQUE INDEX uq_confirming_capture ON public.payment_captures USING btree (order_id) WHERE ((outcome)::text = 'CONFIRMED'::text)`.
- Index `uq_payment_provider_capture` uses `CREATE UNIQUE INDEX uq_payment_provider_capture ON public.payment_captures USING btree (provider, remote_payment_id)`.
- Mutability guard `CREATE TRIGGER payments_append_only BEFORE DELETE OR UPDATE OR TRUNCATE ON payment_captures FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()`.

### `payment_events`

Payment events. Owned by `payments`. Related migrations `0013`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Financial |
| `provider` | `VARCHAR(24)` | no | ? | ? | Financial |
| `event_id` | `VARCHAR(128)` | no | ? | ? | Financial |
| `payload_digest` | `VARCHAR(64)` | no | ? | ? | Financial |
| `event_type` | `VARCHAR(48)` | no | ? | ? | Financial |
| `attempt_id` | `UUID` | yes | ? | FK | Financial |
| `capture_id` | `UUID` | yes | ? | FK | Financial |
| `outcome` | `VARCHAR(64)` | no | ? | ? | Financial |
| `received_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Financial |

- Constraint `payment_events_attempt_id_fkey` uses `FOREIGN KEY (attempt_id) REFERENCES payment_attempts(id)`.
- Constraint `payment_events_capture_id_fkey` uses `FOREIGN KEY (capture_id) REFERENCES payment_captures(id)`.
- Constraint `payment_events_pkey` uses `PRIMARY KEY (id)`.
- Constraint `uq_payment_provider_event` uses `UNIQUE (provider, event_id)`.
- Index `payment_events_pkey` uses `CREATE UNIQUE INDEX payment_events_pkey ON public.payment_events USING btree (id)`.
- Index `uq_payment_provider_event` uses `CREATE UNIQUE INDEX uq_payment_provider_event ON public.payment_events USING btree (provider, event_id)`.
- Mutability guard `CREATE TRIGGER payments_append_only BEFORE DELETE OR UPDATE OR TRUNCATE ON payment_events FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()`.

### `payment_reconciliation_runs`

Payment reconciliation runs. Owned by `payments`. Related migrations `0013`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Financial |
| `payment_attempt_id` | `UUID` | no | ? | FK | Financial |
| `outcome` | `VARCHAR(64)` | no | ? | ? | Financial |
| `capture_count` | `INTEGER` | no | ? | ? | Financial |
| `checked_at` | `TIMESTAMP WITH TIME ZONE` | no | ? | ? | Financial |

- Constraint `payment_reconciliation_runs_payment_attempt_id_fkey` uses `FOREIGN KEY (payment_attempt_id) REFERENCES payment_attempts(id)`.
- Constraint `payment_reconciliation_runs_pkey` uses `PRIMARY KEY (id)`.
- Index `ix_payment_reconciliation_runs_payment_attempt_id` uses `CREATE INDEX ix_payment_reconciliation_runs_payment_attempt_id ON public.payment_reconciliation_runs USING btree (payment_attempt_id)`.
- Index `payment_reconciliation_runs_pkey` uses `CREATE UNIQUE INDEX payment_reconciliation_runs_pkey ON public.payment_reconciliation_runs USING btree (id)`.
- Mutability guard `CREATE TRIGGER payments_append_only BEFORE DELETE OR UPDATE OR TRUNCATE ON payment_reconciliation_runs FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()`.

### `payment_refund_attempts`

Payment refund attempts. Owned by `payments`. Related migrations `0013`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `refund_id` | `UUID` | no | ? | PK, FK | Financial |
| `provider` | `VARCHAR(24)` | no | ? | ? | Financial |
| `remote_refund_id` | `VARCHAR(96)` | yes | ? | ? | Financial |
| `tries` | `INTEGER` | no | ? | ? | Financial |
| `last_tried_at` | `TIMESTAMP WITH TIME ZONE` | no | ? | ? | Financial |
| `provider_status` | `VARCHAR(16)` | yes | ? | ? | Financial |
| `last_error` | `VARCHAR(64)` | yes | ? | ? | Financial |

- Constraint `ck_payment_refund_attempt_tries` uses `CHECK ((tries > 0))`.
- Constraint `payment_refund_attempts_refund_id_fkey` uses `FOREIGN KEY (refund_id) REFERENCES payment_refund_requests(id)`.
- Constraint `payment_refund_attempts_pkey` uses `PRIMARY KEY (refund_id)`.
- Constraint `uq_payment_provider_refund` uses `UNIQUE (provider, remote_refund_id)`.
- Index `payment_refund_attempts_pkey` uses `CREATE UNIQUE INDEX payment_refund_attempts_pkey ON public.payment_refund_attempts USING btree (refund_id)`.
- Index `uq_payment_provider_refund` uses `CREATE UNIQUE INDEX uq_payment_provider_refund ON public.payment_refund_attempts USING btree (provider, remote_refund_id)`.

### `payment_refund_item_allocations`

Payment refund item allocations. Owned by `payments`. Related migrations `0015`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `refund_id` | `UUID` | no | ? | PK, FK | Financial |
| `order_item_id` | `UUID` | no | ? | PK, FK | Financial |
| `amount_paise` | `BIGINT` | no | ? | ? | Financial |

- Constraint `ck_refund_item_allocation_amount` uses `CHECK ((amount_paise > 0))`.
- Constraint `payment_refund_item_allocations_order_item_id_fkey` uses `FOREIGN KEY (order_item_id) REFERENCES order_items(id)`.
- Constraint `payment_refund_item_allocations_refund_id_fkey` uses `FOREIGN KEY (refund_id) REFERENCES payment_refund_requests(id)`.
- Constraint `payment_refund_item_allocations_pkey` uses `PRIMARY KEY (refund_id, order_item_id)`.
- Index `payment_refund_item_allocations_pkey` uses `CREATE UNIQUE INDEX payment_refund_item_allocations_pkey ON public.payment_refund_item_allocations USING btree (refund_id, order_item_id)`.
- Mutability guard `CREATE TRIGGER refund_item_allocations_append_only BEFORE DELETE OR UPDATE OR TRUNCATE ON payment_refund_item_allocations FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()`.

### `payment_refund_requests`

Payment refund requests. Owned by `payments`. Related migrations `0013`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Financial |
| `capture_id` | `UUID` | no | ? | FK | Financial |
| `request_id` | `UUID` | no | ? | ? | Financial |
| `amount_paise` | `BIGINT` | no | ? | ? | Financial |
| `reason` | `VARCHAR(64)` | no | ? | ? | Financial |
| `state` | `VARCHAR(16)` | no | `'REQUESTED'::character varying` | ? | Financial |
| `created_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Financial |

- Constraint `ck_payment_refund_amount` uses `CHECK ((amount_paise > 0))`.
- Constraint `ck_payment_refund_state` uses `CHECK (((state)::text = ANY ((ARRAY['REQUESTED'::character varying, 'PROCESSING'::character varying, 'SETTLED'::character varying, 'REVIEW'::character varying])::text[])))`.
- Constraint `payment_refund_requests_capture_id_fkey` uses `FOREIGN KEY (capture_id) REFERENCES payment_captures(id)`.
- Constraint `payment_refund_requests_pkey` uses `PRIMARY KEY (id)`.
- Constraint `uq_payment_refund_request` uses `UNIQUE (capture_id, request_id)`.
- Index `ix_payment_refund_requests_capture_id` uses `CREATE INDEX ix_payment_refund_requests_capture_id ON public.payment_refund_requests USING btree (capture_id)`.
- Index `payment_refund_requests_pkey` uses `CREATE UNIQUE INDEX payment_refund_requests_pkey ON public.payment_refund_requests USING btree (id)`.
- Index `uq_payment_refund_processing` uses `CREATE UNIQUE INDEX uq_payment_refund_processing ON public.payment_refund_requests USING btree (capture_id) WHERE ((state)::text = 'PROCESSING'::text)`.
- Index `uq_payment_refund_request` uses `CREATE UNIQUE INDEX uq_payment_refund_request ON public.payment_refund_requests USING btree (capture_id, request_id)`.
- Mutability guard `CREATE TRIGGER payments_immutable BEFORE DELETE OR UPDATE ON payment_refund_requests FOR EACH ROW EXECUTE FUNCTION protect_commerce_snapshot('state')`.
- Mutability guard `CREATE TRIGGER payments_no_truncate BEFORE TRUNCATE ON payment_refund_requests FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()`.

## Fulfilment, delivery and accounting

### `delivery_attempts`

Delivery attempts. Owned by `delivery`. Related migrations `0017`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `task_id` | `UUID` | no | ? | FK | Internal |
| `rider_id` | `UUID` | no | ? | FK | Internal |
| `number` | `INTEGER` | no | ? | ? | Internal |
| `state` | `VARCHAR(20)` | no | `'ACCEPTED'::character varying` | ? | Internal |
| `created_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |
| `dispatched_at` | `TIMESTAMP WITH TIME ZONE` | yes | ? | ? | Internal |
| `completed_at` | `TIMESTAMP WITH TIME ZONE` | yes | ? | ? | Internal |
| `failure_reason` | `VARCHAR(32)` | yes | ? | ? | Internal |

- Constraint `ck_delivery_attempt_state` uses `CHECK (((number > 0) AND ((state)::text = ANY ((ARRAY['ACCEPTED'::character varying, 'OUT_FOR_DELIVERY'::character varying, 'DELIVERED'::character varying, 'FAILED'::character varying, 'CANCELLED'::character varying])::text[]))))`.
- Constraint `delivery_attempts_rider_id_fkey` uses `FOREIGN KEY (rider_id) REFERENCES users(id)`.
- Constraint `delivery_attempts_task_id_fkey` uses `FOREIGN KEY (task_id) REFERENCES delivery_tasks(id)`.
- Constraint `delivery_attempts_pkey` uses `PRIMARY KEY (id)`.
- Constraint `uq_delivery_attempt_number` uses `UNIQUE (task_id, number)`.
- Index `delivery_attempts_pkey` uses `CREATE UNIQUE INDEX delivery_attempts_pkey ON public.delivery_attempts USING btree (id)`.
- Index `uq_delivery_attempt_active` uses `CREATE UNIQUE INDEX uq_delivery_attempt_active ON public.delivery_attempts USING btree (task_id) WHERE ((state)::text = ANY ((ARRAY['ACCEPTED'::character varying, 'OUT_FOR_DELIVERY'::character varying])::text[]))`.
- Index `uq_delivery_attempt_number` uses `CREATE UNIQUE INDEX uq_delivery_attempt_number ON public.delivery_attempts USING btree (task_id, number)`.
- Mutability guard `CREATE TRIGGER delivery_immutable BEFORE DELETE OR UPDATE ON delivery_attempts FOR EACH ROW EXECUTE FUNCTION protect_commerce_snapshot('state', 'dispatched_at', 'completed_at', 'failure_reason')`.
- Mutability guard `CREATE TRIGGER delivery_no_truncate BEFORE TRUNCATE ON delivery_attempts FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()`.

### `delivery_door_payments`

Delivery door payments. Owned by `delivery`. Related migrations `0018`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `order_id` | `UUID` | no | ? | PK, FK | Internal |
| `attempt_id` | `UUID` | no | ? | FK | Internal |
| `rider_id` | `UUID` | no | ? | FK | Internal |
| `amount_paise` | `BIGINT` | no | ? | ? | Financial |
| `method` | `VARCHAR(4)` | no | ? | ? | Internal |
| `provider_reference` | `VARCHAR(128)` | yes | ? | ? | Internal |
| `request_id` | `UUID` | no | ? | ? | Internal |
| `collected_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |

- Constraint `ck_delivery_door_payment_amount_method` uses `CHECK (((amount_paise > 0) AND ((((method)::text = 'CASH'::text) AND (provider_reference IS NULL)) OR (((method)::text = 'UPI'::text) AND (provider_reference IS NOT NULL)))))`.
- Constraint `delivery_door_payments_attempt_id_fkey` uses `FOREIGN KEY (attempt_id) REFERENCES delivery_attempts(id)`.
- Constraint `delivery_door_payments_order_id_fkey` uses `FOREIGN KEY (order_id) REFERENCES order_door_collections(order_id)`.
- Constraint `delivery_door_payments_rider_id_fkey` uses `FOREIGN KEY (rider_id) REFERENCES users(id)`.
- Constraint `delivery_door_payments_pkey` uses `PRIMARY KEY (order_id)`.
- Constraint `delivery_door_payments_provider_reference_key` uses `UNIQUE (provider_reference)`.
- Index `delivery_door_payments_pkey` uses `CREATE UNIQUE INDEX delivery_door_payments_pkey ON public.delivery_door_payments USING btree (order_id)`.
- Index `delivery_door_payments_provider_reference_key` uses `CREATE UNIQUE INDEX delivery_door_payments_provider_reference_key ON public.delivery_door_payments USING btree (provider_reference)`.
- Mutability guard `CREATE TRIGGER delivery_proof_append_only BEFORE DELETE OR UPDATE OR TRUNCATE ON delivery_door_payments FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()`.

### `delivery_otp_challenges`

Delivery otp challenges. Owned by `delivery`. Related migrations `0018`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `attempt_id` | `UUID` | no | ? | FK | Internal |
| `code_digest` | `VARCHAR(64)` | no | ? | ? | Credential verifier or secret |
| `created_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |
| `expires_at` | `TIMESTAMP WITH TIME ZONE` | no | ? | ? | Internal |
| `sent_at` | `TIMESTAMP WITH TIME ZONE` | yes | ? | ? | Internal |
| `revoked_at` | `TIMESTAMP WITH TIME ZONE` | yes | ? | ? | Internal |
| `consumed_at` | `TIMESTAMP WITH TIME ZONE` | yes | ? | ? | Internal |
| `failed_attempts` | `INTEGER` | no | `0` | ? | Internal |

- Constraint `ck_delivery_otp_attempts` uses `CHECK (((failed_attempts >= 0) AND (failed_attempts <= 5)))`.
- Constraint `delivery_otp_challenges_attempt_id_fkey` uses `FOREIGN KEY (attempt_id) REFERENCES delivery_attempts(id)`.
- Constraint `delivery_otp_challenges_pkey` uses `PRIMARY KEY (id)`.
- Index `delivery_otp_challenges_pkey` uses `CREATE UNIQUE INDEX delivery_otp_challenges_pkey ON public.delivery_otp_challenges USING btree (id)`.
- Index `uq_delivery_open_otp` uses `CREATE UNIQUE INDEX uq_delivery_open_otp ON public.delivery_otp_challenges USING btree (attempt_id) WHERE ((revoked_at IS NULL) AND (consumed_at IS NULL))`.
- Mutability guard `CREATE TRIGGER delivery_verifier_immutable BEFORE DELETE OR UPDATE ON delivery_otp_challenges FOR EACH ROW EXECUTE FUNCTION protect_commerce_snapshot('sent_at', 'revoked_at', 'consumed_at', 'failed_attempts')`.
- Mutability guard `CREATE TRIGGER delivery_verifier_no_truncate BEFORE TRUNCATE ON delivery_otp_challenges FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()`.

### `delivery_proofs`

Verified delivery evidence tied to one order and delivery attempt. Owned by `delivery`. Related migrations `0018`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `attempt_id` | `UUID` | no | ? | PK, FK | Internal |
| `order_id` | `UUID` | no | ? | FK | Internal |
| `challenge_id` | `UUID` | no | ? | FK | Internal |
| `rider_id` | `UUID` | no | ? | FK | Internal |
| `request_id` | `UUID` | no | ? | ? | Internal |
| `bag_count` | `INTEGER` | no | ? | ? | Internal |
| `verified_at` | `TIMESTAMP WITH TIME ZONE` | no | ? | ? | Internal |

- Constraint `ck_delivery_proof_bag_count` uses `CHECK ((bag_count > 0))`.
- Constraint `delivery_proofs_attempt_id_fkey` uses `FOREIGN KEY (attempt_id) REFERENCES delivery_attempts(id)`.
- Constraint `delivery_proofs_challenge_id_fkey` uses `FOREIGN KEY (challenge_id) REFERENCES delivery_otp_challenges(id)`.
- Constraint `delivery_proofs_order_id_fkey` uses `FOREIGN KEY (order_id) REFERENCES orders(id)`.
- Constraint `delivery_proofs_rider_id_fkey` uses `FOREIGN KEY (rider_id) REFERENCES users(id)`.
- Constraint `delivery_proofs_pkey` uses `PRIMARY KEY (attempt_id)`.
- Constraint `delivery_proofs_challenge_id_key` uses `UNIQUE (challenge_id)`.
- Constraint `delivery_proofs_order_id_key` uses `UNIQUE (order_id)`.
- Index `delivery_proofs_challenge_id_key` uses `CREATE UNIQUE INDEX delivery_proofs_challenge_id_key ON public.delivery_proofs USING btree (challenge_id)`.
- Index `delivery_proofs_order_id_key` uses `CREATE UNIQUE INDEX delivery_proofs_order_id_key ON public.delivery_proofs USING btree (order_id)`.
- Index `delivery_proofs_pkey` uses `CREATE UNIQUE INDEX delivery_proofs_pkey ON public.delivery_proofs USING btree (attempt_id)`.
- Mutability guard `CREATE TRIGGER delivery_proof_append_only BEFORE DELETE OR UPDATE OR TRUNCATE ON delivery_proofs FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()`.

### `delivery_return_dispositions`

Delivery return dispositions. Owned by `delivery`. Related migrations `0019`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `receipt_id` | `UUID` | no | ? | PK, FK | Internal |
| `pick_scan_id` | `UUID` | no | ? | PK, FK | Internal |
| `actor_id` | `UUID` | no | ? | FK | Internal |
| `decision` | `VARCHAR(24)` | no | ? | ? | Internal |
| `request_id` | `UUID` | no | ? | ? | Internal |
| `moved_id` | `UUID` | yes | ? | FK | Internal |
| `decided_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |

- Constraint `ck_return_disposition_decision` uses `CHECK (((decision)::text = ANY ((ARRAY['KEEP_BLOCKED'::character varying, 'SELLABLE'::character varying, 'MISSING_REVIEWED'::character varying])::text[])))`.
- Constraint `delivery_return_dispositions_actor_id_fkey` uses `FOREIGN KEY (actor_id) REFERENCES users(id)`.
- Constraint `delivery_return_dispositions_moved_id_fkey` uses `FOREIGN KEY (moved_id) REFERENCES stock_movements(id)`.
- Constraint `delivery_return_dispositions_receipt_id_pick_scan_id_fkey` uses `FOREIGN KEY (receipt_id, pick_scan_id) REFERENCES delivery_return_receipt_items(receipt_id, pick_scan_id)`.
- Constraint `delivery_return_dispositions_pkey` uses `PRIMARY KEY (receipt_id, pick_scan_id)`.
- Constraint `delivery_return_dispositions_moved_id_key` uses `UNIQUE (moved_id)`.
- Index `delivery_return_dispositions_moved_id_key` uses `CREATE UNIQUE INDEX delivery_return_dispositions_moved_id_key ON public.delivery_return_dispositions USING btree (moved_id)`.
- Index `delivery_return_dispositions_pkey` uses `CREATE UNIQUE INDEX delivery_return_dispositions_pkey ON public.delivery_return_dispositions USING btree (receipt_id, pick_scan_id)`.
- Mutability guard `CREATE TRIGGER delivery_accounting_append_only BEFORE DELETE OR UPDATE OR TRUNCATE ON delivery_return_dispositions FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()`.

### `delivery_return_receipt_items`

Delivery return receipt items. Owned by `delivery`. Related migrations `0019`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `receipt_id` | `UUID` | no | ? | PK, FK | Internal |
| `pick_scan_id` | `UUID` | no | ? | PK, FK | Internal |
| `expected` | `INTEGER` | no | ? | ? | Internal |
| `received` | `INTEGER` | no | ? | ? | Internal |
| `movement_id` | `UUID` | yes | ? | FK | Internal |

- Constraint `ck_return_receipt_item_units` uses `CHECK (((expected > 0) AND ((received >= 0) AND (received <= expected)) AND (((received = 0) AND (movement_id IS NULL)) OR ((received > 0) AND (movement_id IS NOT NULL)))))`.
- Constraint `delivery_return_receipt_items_movement_id_fkey` uses `FOREIGN KEY (movement_id) REFERENCES stock_movements(id)`.
- Constraint `delivery_return_receipt_items_pick_scan_id_fkey` uses `FOREIGN KEY (pick_scan_id) REFERENCES dispatch_lines(pick_scan_id)`.
- Constraint `delivery_return_receipt_items_receipt_id_fkey` uses `FOREIGN KEY (receipt_id) REFERENCES delivery_return_receipts(id)`.
- Constraint `delivery_return_receipt_items_pkey` uses `PRIMARY KEY (receipt_id, pick_scan_id)`.
- Constraint `delivery_return_receipt_items_movement_id_key` uses `UNIQUE (movement_id)`.
- Index `delivery_return_receipt_items_movement_id_key` uses `CREATE UNIQUE INDEX delivery_return_receipt_items_movement_id_key ON public.delivery_return_receipt_items USING btree (movement_id)`.
- Index `delivery_return_receipt_items_pkey` uses `CREATE UNIQUE INDEX delivery_return_receipt_items_pkey ON public.delivery_return_receipt_items USING btree (receipt_id, pick_scan_id)`.
- Mutability guard `CREATE TRIGGER delivery_accounting_append_only BEFORE DELETE OR UPDATE OR TRUNCATE ON delivery_return_receipt_items FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()`.

### `delivery_return_receipts`

Delivery return receipts. Owned by `delivery`. Related migrations `0019`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `task_id` | `UUID` | no | ? | FK | Internal |
| `bag_id` | `UUID` | no | ? | FK | Internal |
| `bin_id` | `UUID` | no | ? | FK | Internal |
| `received_by` | `UUID` | no | ? | FK | Internal |
| `request_id` | `UUID` | no | ? | ? | Internal |
| `received_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |

- Constraint `delivery_return_receipts_bag_id_fkey` uses `FOREIGN KEY (bag_id) REFERENCES order_bags(id)`.
- Constraint `delivery_return_receipts_bin_id_fkey` uses `FOREIGN KEY (bin_id) REFERENCES bins(id)`.
- Constraint `delivery_return_receipts_received_by_fkey` uses `FOREIGN KEY (received_by) REFERENCES users(id)`.
- Constraint `delivery_return_receipts_task_id_fkey` uses `FOREIGN KEY (task_id) REFERENCES delivery_tasks(id)`.
- Constraint `delivery_return_receipts_pkey` uses `PRIMARY KEY (id)`.
- Constraint `delivery_return_receipts_bag_id_key` uses `UNIQUE (bag_id)`.
- Index `delivery_return_receipts_bag_id_key` uses `CREATE UNIQUE INDEX delivery_return_receipts_bag_id_key ON public.delivery_return_receipts USING btree (bag_id)`.
- Index `delivery_return_receipts_pkey` uses `CREATE UNIQUE INDEX delivery_return_receipts_pkey ON public.delivery_return_receipts USING btree (id)`.
- Index `ix_delivery_return_receipts_task_id` uses `CREATE INDEX ix_delivery_return_receipts_task_id ON public.delivery_return_receipts USING btree (task_id)`.
- Mutability guard `CREATE TRIGGER delivery_accounting_append_only BEFORE DELETE OR UPDATE OR TRUNCATE ON delivery_return_receipts FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()`.

### `delivery_tasks`

Delivery tasks. Owned by `delivery`. Related migrations `0017`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `order_id` | `UUID` | no | ? | FK | Internal |
| `store_id` | `UUID` | no | ? | FK | Internal |
| `rider_id` | `UUID` | yes | ? | FK | Internal |
| `state` | `VARCHAR(20)` | no | `'QUEUED'::character varying` | ? | Internal |
| `created_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |

- Constraint `ck_delivery_task_state` uses `CHECK (((state)::text = ANY ((ARRAY['QUEUED'::character varying, 'ASSIGNED'::character varying, 'ACCEPTED'::character varying, 'OUT_FOR_DELIVERY'::character varying, 'DELIVERY_FAILED'::character varying, 'DELIVERED'::character varying, 'CLOSED'::character varying])::text[])))`.
- Constraint `delivery_tasks_order_id_store_id_fkey` uses `FOREIGN KEY (order_id, store_id) REFERENCES orders(id, store_id)`.
- Constraint `delivery_tasks_rider_id_fkey` uses `FOREIGN KEY (rider_id) REFERENCES users(id)`.
- Constraint `delivery_tasks_pkey` uses `PRIMARY KEY (id)`.
- Constraint `delivery_tasks_order_id_key` uses `UNIQUE (order_id)`.
- Index `delivery_tasks_order_id_key` uses `CREATE UNIQUE INDEX delivery_tasks_order_id_key ON public.delivery_tasks USING btree (order_id)`.
- Index `delivery_tasks_pkey` uses `CREATE UNIQUE INDEX delivery_tasks_pkey ON public.delivery_tasks USING btree (id)`.
- Index `ix_delivery_task_store_state` uses `CREATE INDEX ix_delivery_task_store_state ON public.delivery_tasks USING btree (store_id, state, id)`.
- Mutability guard `CREATE TRIGGER delivery_immutable BEFORE DELETE OR UPDATE ON delivery_tasks FOR EACH ROW EXECUTE FUNCTION protect_commerce_snapshot('rider_id', 'state')`.
- Mutability guard `CREATE TRIGGER delivery_no_truncate BEFORE TRUNCATE ON delivery_tasks FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()`.

### `delivery_upi_sessions`

Delivery upi sessions. Owned by `delivery`. Related migrations `0018`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `order_id` | `UUID` | no | ? | FK | Internal |
| `attempt_id` | `UUID` | no | ? | FK | Internal |
| `amount_paise` | `BIGINT` | no | ? | ? | Financial |
| `state` | `VARCHAR(8)` | no | `'CREATING'::character varying` | ? | Internal |
| `qr_id` | `VARCHAR(96)` | yes | ? | ? | Internal |
| `image_url` | `VARCHAR(512)` | yes | ? | ? | Internal |
| `expires_at` | `TIMESTAMP WITH TIME ZONE` | no | ? | ? | Internal |

- Constraint `ck_delivery_upi_state` uses `CHECK (((amount_paise > 0) AND ((state)::text = ANY ((ARRAY['CREATING'::character varying, 'OPEN'::character varying, 'PAID'::character varying, 'REVIEW'::character varying])::text[]))))`.
- Constraint `delivery_upi_sessions_attempt_id_fkey` uses `FOREIGN KEY (attempt_id) REFERENCES delivery_attempts(id)`.
- Constraint `delivery_upi_sessions_order_id_fkey` uses `FOREIGN KEY (order_id) REFERENCES order_door_collections(order_id)`.
- Constraint `delivery_upi_sessions_pkey` uses `PRIMARY KEY (id)`.
- Constraint `delivery_upi_sessions_order_id_key` uses `UNIQUE (order_id)`.
- Constraint `delivery_upi_sessions_qr_id_key` uses `UNIQUE (qr_id)`.
- Index `delivery_upi_sessions_order_id_key` uses `CREATE UNIQUE INDEX delivery_upi_sessions_order_id_key ON public.delivery_upi_sessions USING btree (order_id)`.
- Index `delivery_upi_sessions_pkey` uses `CREATE UNIQUE INDEX delivery_upi_sessions_pkey ON public.delivery_upi_sessions USING btree (id)`.
- Index `delivery_upi_sessions_qr_id_key` uses `CREATE UNIQUE INDEX delivery_upi_sessions_qr_id_key ON public.delivery_upi_sessions USING btree (qr_id)`.
- Mutability guard `CREATE TRIGGER delivery_verifier_immutable BEFORE DELETE OR UPDATE ON delivery_upi_sessions FOR EACH ROW EXECUTE FUNCTION protect_commerce_snapshot('state', 'qr_id', 'image_url', 'expires_at')`.
- Mutability guard `CREATE TRIGGER delivery_verifier_no_truncate BEFORE TRUNCATE ON delivery_upi_sessions FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()`.

### `dispatch_bag_scans`

Dispatch bag scans. Owned by `delivery`. Related migrations `0017`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `attempt_id` | `UUID` | no | ? | PK, FK | Internal |
| `bag_id` | `UUID` | no | ? | PK, FK | Internal |
| `request_id` | `UUID` | no | ? | ? | Internal |
| `scanned_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |

- Constraint `dispatch_bag_scans_attempt_id_fkey` uses `FOREIGN KEY (attempt_id) REFERENCES delivery_attempts(id)`.
- Constraint `dispatch_bag_scans_bag_id_fkey` uses `FOREIGN KEY (bag_id) REFERENCES order_bags(id)`.
- Constraint `dispatch_bag_scans_pkey` uses `PRIMARY KEY (attempt_id, bag_id)`.
- Index `dispatch_bag_scans_pkey` uses `CREATE UNIQUE INDEX dispatch_bag_scans_pkey ON public.dispatch_bag_scans USING btree (attempt_id, bag_id)`.
- Mutability guard `CREATE TRIGGER dispatch_append_only BEFORE DELETE OR UPDATE OR TRUNCATE ON dispatch_bag_scans FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()`.

### `dispatch_lines`

Dispatch lines. Owned by `delivery`. Related migrations `0017`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `pick_scan_id` | `UUID` | no | ? | PK, FK | Internal |
| `attempt_id` | `UUID` | no | ? | FK | Internal |
| `movement_id` | `UUID` | no | ? | FK | Internal |
| `quantity` | `INTEGER` | no | ? | ? | Internal |
| `created_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |

- Constraint `ck_dispatch_line_quantity` uses `CHECK ((quantity > 0))`.
- Constraint `dispatch_lines_attempt_id_fkey` uses `FOREIGN KEY (attempt_id) REFERENCES delivery_attempts(id)`.
- Constraint `dispatch_lines_movement_id_fkey` uses `FOREIGN KEY (movement_id) REFERENCES stock_movements(id)`.
- Constraint `dispatch_lines_pick_scan_id_fkey` uses `FOREIGN KEY (pick_scan_id) REFERENCES pick_scans(id)`.
- Constraint `dispatch_lines_pkey` uses `PRIMARY KEY (pick_scan_id)`.
- Constraint `dispatch_lines_movement_id_key` uses `UNIQUE (movement_id)`.
- Index `dispatch_lines_movement_id_key` uses `CREATE UNIQUE INDEX dispatch_lines_movement_id_key ON public.dispatch_lines USING btree (movement_id)`.
- Index `dispatch_lines_pkey` uses `CREATE UNIQUE INDEX dispatch_lines_pkey ON public.dispatch_lines USING btree (pick_scan_id)`.
- Index `ix_dispatch_lines_attempt_id` uses `CREATE INDEX ix_dispatch_lines_attempt_id ON public.dispatch_lines USING btree (attempt_id)`.
- Mutability guard `CREATE TRIGGER dispatch_append_only BEFORE DELETE OR UPDATE OR TRUNCATE ON dispatch_lines FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()`.

### `invoice_credit_lines`

Invoice credit lines. Owned by `invoicing`. Related migrations `0022`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `credit_id` | `UUID` | no | ? | PK, FK | Financial |
| `invoice_line_id` | `UUID` | no | ? | PK, FK | Financial |
| `quantity` | `INTEGER` | no | ? | ? | Financial |
| `adjustment` | `JSONB` | no | ? | ? | Financial |

- Constraint `ck_credit_note_line_quantity` uses `CHECK ((quantity >= 0))`.
- Constraint `invoice_credit_lines_credit_id_fkey` uses `FOREIGN KEY (credit_id) REFERENCES invoice_credit_notes(id)`.
- Constraint `invoice_credit_lines_invoice_line_id_fkey` uses `FOREIGN KEY (invoice_line_id) REFERENCES invoice_lines(id)`.
- Constraint `invoice_credit_lines_pkey` uses `PRIMARY KEY (credit_id, invoice_line_id)`.
- Index `invoice_credit_lines_pkey` uses `CREATE UNIQUE INDEX invoice_credit_lines_pkey ON public.invoice_credit_lines USING btree (credit_id, invoice_line_id)`.
- Mutability guard `CREATE TRIGGER business_append_only BEFORE DELETE OR UPDATE OR TRUNCATE ON invoice_credit_lines FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()`.

### `invoice_credit_notes`

Invoice credit notes. Owned by `invoicing`. Related migrations `0022`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Financial |
| `invoice_id` | `UUID` | no | ? | FK | Financial |
| `entity_id` | `UUID` | no | ? | FK | Financial |
| `refund_id` | `UUID` | yes | ? | FK | Financial |
| `offline_refund_id` | `UUID` | yes | ? | FK | Financial |
| `number` | `VARCHAR(32)` | no | ? | ? | Financial |
| `issued_by` | `UUID` | no | ? | FK | Financial |
| `issued_at` | `TIMESTAMP WITH TIME ZONE` | no | ? | ? | Financial |
| `amount_paise` | `BIGINT` | no | ? | ? | Financial |
| `reason` | `VARCHAR(120)` | no | ? | ? | Financial |
| `review_ref` | `VARCHAR(120)` | no | ? | ? | Financial |
| `delivery_adjustment` | `JSONB` | no | ? | ? | Financial |

- Constraint `ck_credit_note_amount` uses `CHECK (((amount_paise > 0) AND ((refund_id IS NULL) <> (offline_refund_id IS NULL))))`.
- Constraint `invoice_credit_notes_entity_id_fkey` uses `FOREIGN KEY (entity_id) REFERENCES legal_entities(id)`.
- Constraint `invoice_credit_notes_invoice_id_fkey` uses `FOREIGN KEY (invoice_id) REFERENCES invoices(id)`.
- Constraint `invoice_credit_notes_issued_by_fkey` uses `FOREIGN KEY (issued_by) REFERENCES users(id)`.
- Constraint `invoice_credit_notes_offline_refund_id_fkey` uses `FOREIGN KEY (offline_refund_id) REFERENCES support_offline_refunds(id)`.
- Constraint `invoice_credit_notes_refund_id_fkey` uses `FOREIGN KEY (refund_id) REFERENCES payment_refund_requests(id)`.
- Constraint `invoice_credit_notes_pkey` uses `PRIMARY KEY (id)`.
- Constraint `invoice_credit_notes_offline_refund_id_key` uses `UNIQUE (offline_refund_id)`.
- Constraint `invoice_credit_notes_refund_id_key` uses `UNIQUE (refund_id)`.
- Constraint `uq_credit_note_document_number` uses `UNIQUE (entity_id, number)`.
- Index `invoice_credit_notes_offline_refund_id_key` uses `CREATE UNIQUE INDEX invoice_credit_notes_offline_refund_id_key ON public.invoice_credit_notes USING btree (offline_refund_id)`.
- Index `invoice_credit_notes_pkey` uses `CREATE UNIQUE INDEX invoice_credit_notes_pkey ON public.invoice_credit_notes USING btree (id)`.
- Index `invoice_credit_notes_refund_id_key` uses `CREATE UNIQUE INDEX invoice_credit_notes_refund_id_key ON public.invoice_credit_notes USING btree (refund_id)`.
- Index `ix_invoice_credit_notes_invoice_id` uses `CREATE INDEX ix_invoice_credit_notes_invoice_id ON public.invoice_credit_notes USING btree (invoice_id)`.
- Index `uq_credit_note_document_number` uses `CREATE UNIQUE INDEX uq_credit_note_document_number ON public.invoice_credit_notes USING btree (entity_id, number)`.
- Mutability guard `CREATE TRIGGER business_append_only BEFORE DELETE OR UPDATE OR TRUNCATE ON invoice_credit_notes FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()`.

### `invoice_document_policies`

Invoice document policies. Owned by `invoicing`. Related migrations `0022`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Financial |
| `store_id` | `UUID` | no | ? | FK | Financial |
| `revision` | `INTEGER` | no | ? | ? | Financial |
| `registration_ref` | `VARCHAR(120)` | no | ? | ? | Financial |
| `gstin` | `VARCHAR(15)` | no | ? | ? | Financial |
| `billing_address` | `VARCHAR(500)` | no | ? | ? | Personal or restricted operational data |
| `invoice_series` | `VARCHAR(12)` | no | ? | ? | Financial |
| `credit_series` | `VARCHAR(12)` | no | ? | ? | Financial |
| `fiscal_start_month` | `INTEGER` | no | ? | ? | Financial |
| `approved_by` | `UUID` | no | ? | FK | Financial |
| `review_ref` | `VARCHAR(120)` | no | ? | ? | Financial |
| `created_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Financial |

- Constraint `ck_invoice_document_policy` uses `CHECK (((revision > 0) AND ((fiscal_start_month >= 1) AND (fiscal_start_month <= 12)) AND ((invoice_series)::text <> (credit_series)::text)))`.
- Constraint `invoice_document_policies_approved_by_fkey` uses `FOREIGN KEY (approved_by) REFERENCES users(id)`.
- Constraint `invoice_document_policies_store_id_fkey` uses `FOREIGN KEY (store_id) REFERENCES stores(id)`.
- Constraint `invoice_document_policies_pkey` uses `PRIMARY KEY (id)`.
- Constraint `uq_invoice_document_policy_revision` uses `UNIQUE (store_id, revision)`.
- Index `invoice_document_policies_pkey` uses `CREATE UNIQUE INDEX invoice_document_policies_pkey ON public.invoice_document_policies USING btree (id)`.
- Index `uq_invoice_document_policy_revision` uses `CREATE UNIQUE INDEX uq_invoice_document_policy_revision ON public.invoice_document_policies USING btree (store_id, revision)`.
- Mutability guard `CREATE TRIGGER business_append_only BEFORE DELETE OR UPDATE OR TRUNCATE ON invoice_document_policies FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()`.

### `invoice_document_sequences`

Invoice document sequences. Owned by `invoicing`. Related migrations `0022`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `entity_id` | `UUID` | no | ? | PK, FK | Financial |
| `series` | `VARCHAR(12)` | no | ? | PK | Financial |
| `fiscal_year` | `INTEGER` | no | ? | PK | Financial |
| `last_number` | `INTEGER` | no | ? | ? | Financial |

- Constraint `ck_invoice_last_number` uses `CHECK ((last_number > 0))`.
- Constraint `invoice_document_sequences_entity_id_fkey` uses `FOREIGN KEY (entity_id) REFERENCES legal_entities(id)`.
- Constraint `invoice_document_sequences_pkey` uses `PRIMARY KEY (entity_id, series, fiscal_year)`.
- Index `invoice_document_sequences_pkey` uses `CREATE UNIQUE INDEX invoice_document_sequences_pkey ON public.invoice_document_sequences USING btree (entity_id, series, fiscal_year)`.
- Mutability guard `CREATE TRIGGER business_immutable BEFORE DELETE OR UPDATE ON invoice_document_sequences FOR EACH ROW EXECUTE FUNCTION protect_commerce_snapshot('last_number')`.
- Mutability guard `CREATE TRIGGER business_no_truncate BEFORE TRUNCATE ON invoice_document_sequences FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()`.

### `invoice_lines`

Invoice lines. Owned by `invoicing`. Related migrations `0022`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Financial |
| `invoice_id` | `UUID` | no | ? | FK | Financial |
| `order_item_id` | `UUID` | no | ? | FK | Financial |
| `description` | `VARCHAR(200)` | no | ? | ? | Financial |
| `quantity` | `INTEGER` | no | ? | ? | Financial |
| `unit_price_paise` | `BIGINT` | no | ? | ? | Financial |
| `gross_paise` | `BIGINT` | no | ? | ? | Financial |
| `tax_snapshot` | `JSONB` | no | ? | ? | Financial |

- Constraint `ck_invoice_line_value` uses `CHECK (((quantity > 0) AND (gross_paise >= 0)))`.
- Constraint `invoice_lines_invoice_id_fkey` uses `FOREIGN KEY (invoice_id) REFERENCES invoices(id)`.
- Constraint `invoice_lines_order_item_id_fkey` uses `FOREIGN KEY (order_item_id) REFERENCES order_items(id)`.
- Constraint `invoice_lines_pkey` uses `PRIMARY KEY (id)`.
- Constraint `uq_invoice_order_item` uses `UNIQUE (invoice_id, order_item_id)`.
- Index `invoice_lines_pkey` uses `CREATE UNIQUE INDEX invoice_lines_pkey ON public.invoice_lines USING btree (id)`.
- Index `uq_invoice_order_item` uses `CREATE UNIQUE INDEX uq_invoice_order_item ON public.invoice_lines USING btree (invoice_id, order_item_id)`.
- Mutability guard `CREATE TRIGGER business_append_only BEFORE DELETE OR UPDATE OR TRUNCATE ON invoice_lines FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()`.

### `invoices`

Invoices. Owned by `invoicing`. Related migrations `0022`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Financial |
| `order_id` | `UUID` | no | ? | FK | Financial |
| `store_id` | `UUID` | no | ? | FK | Financial |
| `entity_id` | `UUID` | no | ? | FK | Financial |
| `policy_id` | `UUID` | no | ? | FK | Financial |
| `number` | `VARCHAR(32)` | no | ? | ? | Financial |
| `issued_at` | `TIMESTAMP WITH TIME ZONE` | no | ? | ? | Financial |
| `issued_by` | `UUID` | no | ? | FK | Financial |
| `total_paise` | `BIGINT` | no | ? | ? | Financial |
| `seller_snapshot` | `JSONB` | no | ? | ? | Financial |
| `address_snapshot` | `JSONB` | no | ? | ? | Personal or restricted operational data |
| `supply_snapshot` | `JSONB` | no | ? | ? | Financial |
| `delivery_snapshot` | `JSONB` | no | ? | ? | Financial |
| `payment_method` | `VARCHAR(8)` | no | ? | ? | Financial |

- Constraint `ck_invoice_total` uses `CHECK ((total_paise >= 0))`.
- Constraint `invoices_entity_id_fkey` uses `FOREIGN KEY (entity_id) REFERENCES legal_entities(id)`.
- Constraint `invoices_issued_by_fkey` uses `FOREIGN KEY (issued_by) REFERENCES users(id)`.
- Constraint `invoices_order_id_fkey` uses `FOREIGN KEY (order_id) REFERENCES orders(id)`.
- Constraint `invoices_policy_id_fkey` uses `FOREIGN KEY (policy_id) REFERENCES invoice_document_policies(id)`.
- Constraint `invoices_store_id_fkey` uses `FOREIGN KEY (store_id) REFERENCES stores(id)`.
- Constraint `invoices_pkey` uses `PRIMARY KEY (id)`.
- Constraint `invoices_order_id_key` uses `UNIQUE (order_id)`.
- Constraint `uq_invoice_document_number` uses `UNIQUE (entity_id, number)`.
- Index `invoices_order_id_key` uses `CREATE UNIQUE INDEX invoices_order_id_key ON public.invoices USING btree (order_id)`.
- Index `invoices_pkey` uses `CREATE UNIQUE INDEX invoices_pkey ON public.invoices USING btree (id)`.
- Index `ix_invoices_store_id` uses `CREATE INDEX ix_invoices_store_id ON public.invoices USING btree (store_id)`.
- Index `uq_invoice_document_number` uses `CREATE UNIQUE INDEX uq_invoice_document_number ON public.invoices USING btree (entity_id, number)`.
- Mutability guard `CREATE TRIGGER business_append_only BEFORE DELETE OR UPDATE OR TRUNCATE ON invoices FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()`.

### `order_bag_events`

Order bag events. Owned by `fulfilment`. Related migrations `0016`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `bag_id` | `UUID` | no | ? | FK | Internal |
| `actor_id` | `UUID` | no | ? | FK | Internal |
| `request_id` | `UUID` | no | ? | ? | Internal |
| `action` | `VARCHAR(24)` | no | ? | ? | Internal |
| `created_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |

- Constraint `order_bag_events_actor_id_fkey` uses `FOREIGN KEY (actor_id) REFERENCES users(id)`.
- Constraint `order_bag_events_bag_id_fkey` uses `FOREIGN KEY (bag_id) REFERENCES order_bags(id)`.
- Constraint `order_bag_events_pkey` uses `PRIMARY KEY (id)`.
- Constraint `uq_order_bag_event_request` uses `UNIQUE (bag_id, request_id, action)`.
- Index `ix_order_bag_event_bag` uses `CREATE INDEX ix_order_bag_event_bag ON public.order_bag_events USING btree (bag_id)`.
- Index `order_bag_events_pkey` uses `CREATE UNIQUE INDEX order_bag_events_pkey ON public.order_bag_events USING btree (id)`.
- Index `uq_order_bag_event_request` uses `CREATE UNIQUE INDEX uq_order_bag_event_request ON public.order_bag_events USING btree (bag_id, request_id, action)`.
- Mutability guard `CREATE TRIGGER fulfilment_append_only BEFORE DELETE OR UPDATE OR TRUNCATE ON order_bag_events FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()`.

### `order_bag_items`

Order bag items. Owned by `fulfilment`. Related migrations `0016`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `bag_id` | `UUID` | no | ? | PK, FK | Internal |
| `pick_scan_id` | `UUID` | no | ? | PK, FK | Internal |
| `quantity` | `INTEGER` | no | ? | ? | Internal |

- Constraint `ck_order_bag_item_quantity` uses `CHECK ((quantity > 0))`.
- Constraint `order_bag_items_bag_id_fkey` uses `FOREIGN KEY (bag_id) REFERENCES order_bags(id)`.
- Constraint `order_bag_items_pick_scan_id_fkey` uses `FOREIGN KEY (pick_scan_id) REFERENCES pick_scans(id)`.
- Constraint `order_bag_items_pkey` uses `PRIMARY KEY (bag_id, pick_scan_id)`.
- Index `order_bag_items_pkey` uses `CREATE UNIQUE INDEX order_bag_items_pkey ON public.order_bag_items USING btree (bag_id, pick_scan_id)`.
- Mutability guard `CREATE TRIGGER fulfilment_immutable BEFORE DELETE OR UPDATE ON order_bag_items FOR EACH ROW EXECUTE FUNCTION protect_commerce_snapshot('quantity')`.
- Mutability guard `CREATE TRIGGER fulfilment_no_truncate BEFORE TRUNCATE ON order_bag_items FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()`.

### `order_bags`

Order bags. Owned by `fulfilment`. Related migrations `0016`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `task_id` | `UUID` | no | ? | FK | Internal |
| `label_code` | `VARCHAR(48)` | no | ? | ? | Internal |
| `state` | `VARCHAR(12)` | no | `'OPEN'::character varying` | ? | Internal |
| `created_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |

- Constraint `ck_order_bag_state` uses `CHECK (((state)::text = ANY ((ARRAY['OPEN'::character varying, 'SEALED'::character varying, 'VOIDED'::character varying, 'DISPATCHED'::character varying])::text[])))`.
- Constraint `order_bags_task_id_fkey` uses `FOREIGN KEY (task_id) REFERENCES pick_tasks(id)`.
- Constraint `order_bags_pkey` uses `PRIMARY KEY (id)`.
- Constraint `order_bags_label_code_key` uses `UNIQUE (label_code)`.
- Index `ix_order_bags_task_id` uses `CREATE INDEX ix_order_bags_task_id ON public.order_bags USING btree (task_id)`.
- Index `order_bags_label_code_key` uses `CREATE UNIQUE INDEX order_bags_label_code_key ON public.order_bags USING btree (label_code)`.
- Index `order_bags_pkey` uses `CREATE UNIQUE INDEX order_bags_pkey ON public.order_bags USING btree (id)`.
- Mutability guard `CREATE TRIGGER fulfilment_immutable BEFORE DELETE OR UPDATE ON order_bags FOR EACH ROW EXECUTE FUNCTION protect_commerce_snapshot('state')`.
- Mutability guard `CREATE TRIGGER fulfilment_no_truncate BEFORE TRUNCATE ON order_bags FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()`.

### `order_fulfilment_adjustments`

Order fulfilment adjustments. Owned by `fulfilment`. Related migrations `0020`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `order_id` | `UUID` | no | ? | FK | Internal |
| `order_item_id` | `UUID` | yes | ? | FK | Internal |
| `quantity` | `INTEGER` | no | ? | ? | Internal |
| `amount_paise` | `BIGINT` | no | ? | ? | Financial |
| `reason` | `VARCHAR(24)` | no | ? | ? | Internal |
| `request_id` | `UUID` | no | ? | ? | Internal |
| `actor_id` | `UUID` | no | ? | FK | Internal |
| `created_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |

- Constraint `ck_fulfilment_adjustment_amount` uses `CHECK ((amount_paise >= 0))`.
- Constraint `order_fulfilment_adjustments_actor_id_fkey` uses `FOREIGN KEY (actor_id) REFERENCES users(id)`.
- Constraint `order_fulfilment_adjustments_order_id_fkey` uses `FOREIGN KEY (order_id) REFERENCES orders(id)`.
- Constraint `order_fulfilment_adjustments_order_item_id_fkey` uses `FOREIGN KEY (order_item_id) REFERENCES order_items(id)`.
- Constraint `order_fulfilment_adjustments_pkey` uses `PRIMARY KEY (id)`.
- Constraint `uq_fulfilment_adjustment_request` uses `UNIQUE (order_id, request_id)`.
- Index `order_fulfilment_adjustments_pkey` uses `CREATE UNIQUE INDEX order_fulfilment_adjustments_pkey ON public.order_fulfilment_adjustments USING btree (id)`.
- Index `uq_fulfilment_adjustment_request` uses `CREATE UNIQUE INDEX uq_fulfilment_adjustment_request ON public.order_fulfilment_adjustments USING btree (order_id, request_id)`.
- Mutability guard `CREATE TRIGGER fulfilment_adjustment_append_only BEFORE DELETE OR UPDATE OR TRUNCATE ON order_fulfilment_adjustments FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()`.

### `pick_scans`

Pick scans. Owned by `fulfilment`. Related migrations `0016`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `task_id` | `UUID` | no | ? | FK | Internal |
| `task_item_id` | `UUID` | no | ? | FK | Internal |
| `allocation_id` | `UUID` | no | ? | FK | Internal |
| `movement_id` | `UUID` | no | ? | FK | Internal |
| `picker_id` | `UUID` | no | ? | FK | Internal |
| `scan_ref` | `UUID` | no | ? | ? | Internal |
| `quantity` | `INTEGER` | no | ? | ? | Internal |
| `unpicked` | `INTEGER` | no | `0` | ? | Internal |
| `dispatched` | `INTEGER` | no | `0` | ? | Internal |
| `created_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |

- Constraint `ck_pick_scan_custody` uses `CHECK (((quantity > 0) AND (unpicked >= 0) AND (dispatched >= 0) AND ((unpicked + dispatched) <= quantity)))`.
- Constraint `pick_scans_allocation_id_fkey` uses `FOREIGN KEY (allocation_id) REFERENCES reservation_allocations(id)`.
- Constraint `pick_scans_movement_id_fkey` uses `FOREIGN KEY (movement_id) REFERENCES stock_movements(id)`.
- Constraint `pick_scans_picker_id_fkey` uses `FOREIGN KEY (picker_id) REFERENCES users(id)`.
- Constraint `pick_scans_task_id_fkey` uses `FOREIGN KEY (task_id) REFERENCES pick_tasks(id)`.
- Constraint `pick_scans_task_item_id_fkey` uses `FOREIGN KEY (task_item_id) REFERENCES pick_task_items(id)`.
- Constraint `pick_scans_pkey` uses `PRIMARY KEY (id)`.
- Constraint `pick_scans_movement_id_key` uses `UNIQUE (movement_id)`.
- Constraint `uq_pick_scan_reference` uses `UNIQUE (task_id, scan_ref)`.
- Index `ix_pick_scan_allocation` uses `CREATE INDEX ix_pick_scan_allocation ON public.pick_scans USING btree (allocation_id)`.
- Index `pick_scans_movement_id_key` uses `CREATE UNIQUE INDEX pick_scans_movement_id_key ON public.pick_scans USING btree (movement_id)`.
- Index `pick_scans_pkey` uses `CREATE UNIQUE INDEX pick_scans_pkey ON public.pick_scans USING btree (id)`.
- Index `uq_pick_scan_reference` uses `CREATE UNIQUE INDEX uq_pick_scan_reference ON public.pick_scans USING btree (task_id, scan_ref)`.
- Mutability guard `CREATE TRIGGER fulfilment_immutable BEFORE DELETE OR UPDATE ON pick_scans FOR EACH ROW EXECUTE FUNCTION protect_commerce_snapshot('unpicked', 'dispatched')`.
- Mutability guard `CREATE TRIGGER fulfilment_no_truncate BEFORE TRUNCATE ON pick_scans FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()`.
- Mutability guard `CREATE TRIGGER pick_scan_scope BEFORE INSERT OR UPDATE ON pick_scans FOR EACH ROW EXECUTE FUNCTION validate_pick_scan_scope()`.

### `pick_task_items`

Pick task items. Owned by `fulfilment`. Related migrations `0016`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `task_id` | `UUID` | no | ? | FK | Internal |
| `order_item_id` | `UUID` | no | ? | FK | Internal |
| `quantity` | `INTEGER` | no | ? | ? | Internal |

- Constraint `ck_pick_task_item_quantity` uses `CHECK ((quantity > 0))`.
- Constraint `pick_task_items_order_item_id_fkey` uses `FOREIGN KEY (order_item_id) REFERENCES order_items(id)`.
- Constraint `pick_task_items_task_id_fkey` uses `FOREIGN KEY (task_id) REFERENCES pick_tasks(id)`.
- Constraint `pick_task_items_pkey` uses `PRIMARY KEY (id)`.
- Constraint `uq_pick_task_order_item` uses `UNIQUE (task_id, order_item_id)`.
- Index `pick_task_items_pkey` uses `CREATE UNIQUE INDEX pick_task_items_pkey ON public.pick_task_items USING btree (id)`.
- Index `uq_pick_task_order_item` uses `CREATE UNIQUE INDEX uq_pick_task_order_item ON public.pick_task_items USING btree (task_id, order_item_id)`.
- Mutability guard `CREATE TRIGGER fulfilment_append_only BEFORE DELETE OR UPDATE OR TRUNCATE ON pick_task_items FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()`.

### `pick_tasks`

Pick tasks. Owned by `fulfilment`. Related migrations `0016`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `order_id` | `UUID` | no | ? | FK | Internal |
| `store_id` | `UUID` | no | ? | FK | Internal |
| `picker_id` | `UUID` | yes | ? | FK | Internal |
| `state` | `VARCHAR(12)` | no | `'QUEUED'::character varying` | ? | Internal |
| `created_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |

- Constraint `ck_pick_task_state` uses `CHECK (((state)::text = ANY ((ARRAY['QUEUED'::character varying, 'ASSIGNED'::character varying, 'PICKING'::character varying, 'PACKED'::character varying, 'CANCELLED'::character varying])::text[])))`.
- Constraint `pick_tasks_order_id_store_id_fkey` uses `FOREIGN KEY (order_id, store_id) REFERENCES orders(id, store_id)`.
- Constraint `pick_tasks_picker_id_fkey` uses `FOREIGN KEY (picker_id) REFERENCES users(id)`.
- Constraint `pick_tasks_pkey` uses `PRIMARY KEY (id)`.
- Constraint `pick_tasks_order_id_key` uses `UNIQUE (order_id)`.
- Index `ix_pick_task_store_state` uses `CREATE INDEX ix_pick_task_store_state ON public.pick_tasks USING btree (store_id, state, id)`.
- Index `pick_tasks_order_id_key` uses `CREATE UNIQUE INDEX pick_tasks_order_id_key ON public.pick_tasks USING btree (order_id)`.
- Index `pick_tasks_pkey` uses `CREATE UNIQUE INDEX pick_tasks_pkey ON public.pick_tasks USING btree (id)`.
- Mutability guard `CREATE TRIGGER fulfilment_immutable BEFORE DELETE OR UPDATE ON pick_tasks FOR EACH ROW EXECUTE FUNCTION protect_commerce_snapshot('picker_id', 'state')`.
- Mutability guard `CREATE TRIGGER fulfilment_no_truncate BEFORE TRUNCATE ON pick_tasks FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()`.

### `rider_assignment_events`

Rider assignment events. Owned by `delivery`. Related migrations `0017`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `task_id` | `UUID` | no | ? | FK | Internal |
| `rider_id` | `UUID` | no | ? | FK | Internal |
| `actor_id` | `UUID` | no | ? | FK | Internal |
| `request_id` | `UUID` | no | ? | ? | Internal |
| `action` | `VARCHAR(16)` | no | ? | ? | Internal |
| `created_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |

- Constraint `rider_assignment_events_actor_id_fkey` uses `FOREIGN KEY (actor_id) REFERENCES users(id)`.
- Constraint `rider_assignment_events_rider_id_fkey` uses `FOREIGN KEY (rider_id) REFERENCES users(id)`.
- Constraint `rider_assignment_events_task_id_fkey` uses `FOREIGN KEY (task_id) REFERENCES delivery_tasks(id)`.
- Constraint `rider_assignment_events_pkey` uses `PRIMARY KEY (id)`.
- Constraint `uq_rider_assignment_request` uses `UNIQUE (task_id, request_id, action)`.
- Index `ix_rider_assignment_task` uses `CREATE INDEX ix_rider_assignment_task ON public.rider_assignment_events USING btree (task_id)`.
- Index `rider_assignment_events_pkey` uses `CREATE UNIQUE INDEX rider_assignment_events_pkey ON public.rider_assignment_events USING btree (id)`.
- Index `uq_rider_assignment_request` uses `CREATE UNIQUE INDEX uq_rider_assignment_request ON public.rider_assignment_events USING btree (task_id, request_id, action)`.
- Mutability guard `CREATE TRIGGER dispatch_append_only BEFORE DELETE OR UPDATE OR TRUNCATE ON rider_assignment_events FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()`.

### `rider_cash_settlement_items`

Rider cash settlement items. Owned by `delivery`. Related migrations `0019`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `order_id` | `UUID` | no | ? | PK, FK | Internal |
| `settlement_id` | `UUID` | no | ? | FK | Internal |

- Constraint `rider_cash_settlement_items_order_id_fkey` uses `FOREIGN KEY (order_id) REFERENCES delivery_door_payments(order_id)`.
- Constraint `rider_cash_settlement_items_settlement_id_fkey` uses `FOREIGN KEY (settlement_id) REFERENCES rider_cash_settlements(id)`.
- Constraint `rider_cash_settlement_items_pkey` uses `PRIMARY KEY (order_id)`.
- Index `ix_rider_cash_settlement_items_settlement_id` uses `CREATE INDEX ix_rider_cash_settlement_items_settlement_id ON public.rider_cash_settlement_items USING btree (settlement_id)`.
- Index `rider_cash_settlement_items_pkey` uses `CREATE UNIQUE INDEX rider_cash_settlement_items_pkey ON public.rider_cash_settlement_items USING btree (order_id)`.
- Mutability guard `CREATE TRIGGER delivery_accounting_append_only BEFORE DELETE OR UPDATE OR TRUNCATE ON rider_cash_settlement_items FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()`.

### `rider_cash_settlements`

Rider cash settlements. Owned by `delivery`. Related migrations `0019`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `store_id` | `UUID` | no | ? | FK | Internal |
| `rider_id` | `UUID` | no | ? | FK | Internal |
| `received_by` | `UUID` | no | ? | FK | Internal |
| `expected_paise` | `BIGINT` | no | ? | ? | Financial |
| `received_paise` | `BIGINT` | no | ? | ? | Financial |
| `state` | `VARCHAR(20)` | no | ? | ? | Internal |
| `reviewed_by` | `UUID` | yes | ? | FK | Internal |
| `review_reason` | `VARCHAR(500)` | yes | ? | ? | Internal |
| `reviewed_at` | `TIMESTAMP WITH TIME ZONE` | yes | ? | ? | Internal |
| `received_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |

- Constraint `ck_rider_cash_settlement_state` uses `CHECK (((expected_paise > 0) AND (received_paise >= 0) AND ((state)::text = ANY ((ARRAY['VERIFIED'::character varying, 'VARIANCE'::character varying, 'VARIANCE_RESOLVED'::character varying])::text[]))))`.
- Constraint `rider_cash_settlements_received_by_fkey` uses `FOREIGN KEY (received_by) REFERENCES users(id)`.
- Constraint `rider_cash_settlements_reviewed_by_fkey` uses `FOREIGN KEY (reviewed_by) REFERENCES users(id)`.
- Constraint `rider_cash_settlements_rider_id_fkey` uses `FOREIGN KEY (rider_id) REFERENCES users(id)`.
- Constraint `rider_cash_settlements_store_id_fkey` uses `FOREIGN KEY (store_id) REFERENCES stores(id)`.
- Constraint `rider_cash_settlements_pkey` uses `PRIMARY KEY (id)`.
- Index `ix_rider_cash_settlements_store_id` uses `CREATE INDEX ix_rider_cash_settlements_store_id ON public.rider_cash_settlements USING btree (store_id)`.
- Index `rider_cash_settlements_pkey` uses `CREATE UNIQUE INDEX rider_cash_settlements_pkey ON public.rider_cash_settlements USING btree (id)`.
- Mutability guard `CREATE TRIGGER cash_settlement_immutable BEFORE DELETE OR UPDATE ON rider_cash_settlements FOR EACH ROW EXECUTE FUNCTION protect_commerce_snapshot('state', 'reviewed_by', 'review_reason', 'reviewed_at')`.
- Mutability guard `CREATE TRIGGER cash_settlement_no_truncate BEFORE TRUNCATE ON rider_cash_settlements FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()`.

### `short_pick_reports`

Short pick reports. Owned by `fulfilment`. Related migrations `0020`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `task_id` | `UUID` | no | ? | FK | Internal |
| `allocation_id` | `UUID` | no | ? | FK | Internal |
| `reported_by` | `UUID` | no | ? | FK | Internal |
| `scan_ref` | `UUID` | no | ? | ? | Internal |
| `reason` | `VARCHAR(24)` | no | ? | ? | Internal |
| `missing` | `INTEGER` | no | ? | ? | Internal |
| `still_unallocated` | `INTEGER` | no | ? | ? | Internal |
| `state` | `VARCHAR(16)` | no | ? | ? | Internal |
| `decided_by` | `UUID` | yes | ? | FK | Internal |
| `decided_at` | `TIMESTAMP WITH TIME ZONE` | yes | ? | ? | Internal |

- Constraint `ck_short_pick_quantity_state` uses `CHECK (((missing > 0) AND ((still_unallocated >= 0) AND (still_unallocated <= missing)) AND ((state)::text = ANY ((ARRAY['UNRESOLVED'::character varying, 'REALLOCATED'::character varying, 'CANCELLED'::character varying])::text[]))))`.
- Constraint `short_pick_reports_allocation_id_fkey` uses `FOREIGN KEY (allocation_id) REFERENCES reservation_allocations(id)`.
- Constraint `short_pick_reports_decided_by_fkey` uses `FOREIGN KEY (decided_by) REFERENCES users(id)`.
- Constraint `short_pick_reports_reported_by_fkey` uses `FOREIGN KEY (reported_by) REFERENCES users(id)`.
- Constraint `short_pick_reports_task_id_fkey` uses `FOREIGN KEY (task_id) REFERENCES pick_tasks(id)`.
- Constraint `short_pick_reports_pkey` uses `PRIMARY KEY (id)`.
- Constraint `uq_short_pick_reference` uses `UNIQUE (task_id, scan_ref)`.
- Index `ix_short_pick_reports_task_id` uses `CREATE INDEX ix_short_pick_reports_task_id ON public.short_pick_reports USING btree (task_id)`.
- Index `short_pick_reports_pkey` uses `CREATE UNIQUE INDEX short_pick_reports_pkey ON public.short_pick_reports USING btree (id)`.
- Index `uq_short_pick_reference` uses `CREATE UNIQUE INDEX uq_short_pick_reference ON public.short_pick_reports USING btree (task_id, scan_ref)`.
- Mutability guard `CREATE TRIGGER fulfilment_resolution_immutable BEFORE DELETE OR UPDATE ON short_pick_reports FOR EACH ROW EXECUTE FUNCTION protect_commerce_snapshot('state', 'decided_by', 'decided_at')`.
- Mutability guard `CREATE TRIGGER fulfilment_resolution_no_truncate BEFORE TRUNCATE ON short_pick_reports FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()`.

### `unpick_tasks`

Unpick tasks. Owned by `fulfilment`. Related migrations `0020`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `pick_task_id` | `UUID` | no | ? | FK | Internal |
| `scan_id` | `UUID` | no | ? | FK | Internal |
| `quantity` | `INTEGER` | no | ? | ? | Internal |
| `reason` | `VARCHAR(16)` | no | ? | ? | Internal |
| `movement_id` | `UUID` | yes | ? | FK | Internal |
| `finished_by` | `UUID` | yes | ? | FK | Internal |
| `finished_at` | `TIMESTAMP WITH TIME ZONE` | yes | ? | ? | Internal |

- Constraint `ck_unpick_quantity` uses `CHECK ((quantity > 0))`.
- Constraint `ck_unpick_reason` uses `CHECK (((reason)::text = ANY ((ARRAY['CANCELLATION'::character varying, 'SAFETY_HOLD'::character varying])::text[])))`.
- Constraint `unpick_tasks_finished_by_fkey` uses `FOREIGN KEY (finished_by) REFERENCES users(id)`.
- Constraint `unpick_tasks_movement_id_fkey` uses `FOREIGN KEY (movement_id) REFERENCES stock_movements(id)`.
- Constraint `unpick_tasks_pick_task_id_fkey` uses `FOREIGN KEY (pick_task_id) REFERENCES pick_tasks(id)`.
- Constraint `unpick_tasks_scan_id_fkey` uses `FOREIGN KEY (scan_id) REFERENCES pick_scans(id)`.
- Constraint `unpick_tasks_pkey` uses `PRIMARY KEY (id)`.
- Constraint `unpick_tasks_movement_id_key` uses `UNIQUE (movement_id)`.
- Constraint `unpick_tasks_scan_id_key` uses `UNIQUE (scan_id)`.
- Index `ix_unpick_tasks_pick_task_id` uses `CREATE INDEX ix_unpick_tasks_pick_task_id ON public.unpick_tasks USING btree (pick_task_id)`.
- Index `unpick_tasks_movement_id_key` uses `CREATE UNIQUE INDEX unpick_tasks_movement_id_key ON public.unpick_tasks USING btree (movement_id)`.
- Index `unpick_tasks_pkey` uses `CREATE UNIQUE INDEX unpick_tasks_pkey ON public.unpick_tasks USING btree (id)`.
- Index `unpick_tasks_scan_id_key` uses `CREATE UNIQUE INDEX unpick_tasks_scan_id_key ON public.unpick_tasks USING btree (scan_id)`.
- Mutability guard `CREATE TRIGGER fulfilment_resolution_immutable BEFORE DELETE OR UPDATE ON unpick_tasks FOR EACH ROW EXECUTE FUNCTION protect_commerce_snapshot('movement_id', 'finished_by', 'finished_at')`.
- Mutability guard `CREATE TRIGGER fulfilment_resolution_no_truncate BEFORE TRUNCATE ON unpick_tasks FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()`.

## Support and notifications

### `notification_attempts`

Notification attempts. Owned by `notifications`. Related migrations `0021`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `notification_id` | `UUID` | no | ? | FK | Internal |
| `number` | `INTEGER` | no | ? | ? | Internal |
| `outcome` | `VARCHAR(24)` | no | ? | ? | Internal |
| `error_code` | `VARCHAR(64)` | yes | ? | ? | Internal |
| `created_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |

- Constraint `ck_notification_attempt_number` uses `CHECK ((number > 0))`.
- Constraint `notification_attempts_notification_id_fkey` uses `FOREIGN KEY (notification_id) REFERENCES notification_records(id)`.
- Constraint `notification_attempts_pkey` uses `PRIMARY KEY (id)`.
- Constraint `uq_notification_attempt_number` uses `UNIQUE (notification_id, number)`.
- Index `notification_attempts_pkey` uses `CREATE UNIQUE INDEX notification_attempts_pkey ON public.notification_attempts USING btree (id)`.
- Index `uq_notification_attempt_number` uses `CREATE UNIQUE INDEX uq_notification_attempt_number ON public.notification_attempts USING btree (notification_id, number)`.
- Mutability guard `CREATE TRIGGER notifications_append_only BEFORE DELETE OR UPDATE OR TRUNCATE ON notification_attempts FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()`.

### `notification_preferences`

Notification preferences. Owned by `notifications`. Related migrations `0021`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `customer_id` | `UUID` | no | ? | PK, FK | Internal |
| `channel` | `VARCHAR(8)` | no | ? | PK | Internal |
| `optional_enabled` | `BOOLEAN` | no | `false` | ? | Internal |

- Constraint `ck_notification_preference_channel` uses `CHECK (((channel)::text = ANY ((ARRAY['SMS'::character varying, 'PUSH'::character varying, 'EMAIL'::character varying])::text[])))`.
- Constraint `notification_preferences_customer_id_fkey` uses `FOREIGN KEY (customer_id) REFERENCES customer_profiles(user_id)`.
- Constraint `notification_preferences_pkey` uses `PRIMARY KEY (customer_id, channel)`.
- Index `notification_preferences_pkey` uses `CREATE UNIQUE INDEX notification_preferences_pkey ON public.notification_preferences USING btree (customer_id, channel)`.

### `notification_records`

Notification records. Owned by `notifications`. Related migrations `0021`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `event_id` | `UUID` | no | ? | FK | Internal |
| `template_id` | `UUID` | no | ? | FK | Internal |
| `channel` | `VARCHAR(8)` | no | ? | ? | Internal |
| `provider` | `VARCHAR(16)` | no | ? | ? | Internal |
| `provider_reference` | `VARCHAR(128)` | yes | ? | ? | Internal |
| `state` | `VARCHAR(12)` | no | `'PENDING'::character varying` | ? | Internal |

- Constraint `ck_notification_state` uses `CHECK (((state)::text = ANY ((ARRAY['PENDING'::character varying, 'SUBMITTED'::character varying, 'DELIVERED'::character varying, 'FAILED'::character varying, 'REVIEW'::character varying])::text[])))`.
- Constraint `notification_records_event_id_fkey` uses `FOREIGN KEY (event_id) REFERENCES outbox_events(id)`.
- Constraint `notification_records_template_id_fkey` uses `FOREIGN KEY (template_id) REFERENCES notification_templates(id)`.
- Constraint `notification_records_pkey` uses `PRIMARY KEY (id)`.
- Constraint `uq_notification_event_channel` uses `UNIQUE (event_id, channel)`.
- Constraint `uq_notification_provider_reference` uses `UNIQUE (provider, provider_reference)`.
- Index `notification_records_pkey` uses `CREATE UNIQUE INDEX notification_records_pkey ON public.notification_records USING btree (id)`.
- Index `uq_notification_event_channel` uses `CREATE UNIQUE INDEX uq_notification_event_channel ON public.notification_records USING btree (event_id, channel)`.
- Index `uq_notification_provider_reference` uses `CREATE UNIQUE INDEX uq_notification_provider_reference ON public.notification_records USING btree (provider, provider_reference)`.
- Mutability guard `CREATE TRIGGER notifications_immutable BEFORE DELETE OR UPDATE ON notification_records FOR EACH ROW EXECUTE FUNCTION protect_commerce_snapshot('state', 'provider_reference')`.
- Mutability guard `CREATE TRIGGER notifications_no_truncate BEFORE TRUNCATE ON notification_records FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()`.

### `notification_templates`

Notification templates. Owned by `notifications`. Related migrations `0021`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `event_type` | `VARCHAR(48)` | no | ? | ? | Internal |
| `channel` | `VARCHAR(8)` | no | ? | ? | Internal |
| `revision` | `INTEGER` | no | ? | ? | Internal |
| `template_ref` | `VARCHAR(96)` | no | ? | ? | Internal |
| `approved_by` | `UUID` | no | ? | FK | Internal |
| `approved_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |

- Constraint `ck_notification_template` uses `CHECK (((revision > 0) AND ((channel)::text = ANY ((ARRAY['SMS'::character varying, 'PUSH'::character varying, 'EMAIL'::character varying])::text[]))))`.
- Constraint `notification_templates_approved_by_fkey` uses `FOREIGN KEY (approved_by) REFERENCES users(id)`.
- Constraint `notification_templates_pkey` uses `PRIMARY KEY (id)`.
- Constraint `uq_notification_template_revision` uses `UNIQUE (event_type, channel, revision)`.
- Index `notification_templates_pkey` uses `CREATE UNIQUE INDEX notification_templates_pkey ON public.notification_templates USING btree (id)`.
- Index `uq_notification_template_revision` uses `CREATE UNIQUE INDEX uq_notification_template_revision ON public.notification_templates USING btree (event_type, channel, revision)`.
- Mutability guard `CREATE TRIGGER notifications_append_only BEFORE DELETE OR UPDATE OR TRUNCATE ON notification_templates FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()`.

### `outbox_events`

Durable asynchronous effects committed with their business source. Owned by `notifications`. Related migrations `0021`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `aggregate_type` | `VARCHAR(24)` | no | ? | ? | Internal |
| `aggregate_id` | `UUID` | no | ? | ? | Internal |
| `version` | `INTEGER` | no | ? | ? | Internal |
| `event_type` | `VARCHAR(48)` | no | ? | ? | Internal |
| `store_id` | `UUID` | no | ? | FK | Internal |
| `customer_id` | `UUID` | no | ? | FK | Internal |
| `payload` | `JSONB` | no | ? | ? | Internal |
| `created_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |
| `state` | `VARCHAR(8)` | no | `'PENDING'::character varying` | ? | Internal |
| `attempts` | `INTEGER` | no | `0` | ? | Internal |
| `replays` | `INTEGER` | no | `0` | ? | Internal |
| `next_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |
| `lease_id` | `UUID` | yes | ? | ? | Internal |
| `leased_until` | `TIMESTAMP WITH TIME ZONE` | yes | ? | ? | Internal |
| `finished_at` | `TIMESTAMP WITH TIME ZONE` | yes | ? | ? | Internal |
| `last_error` | `VARCHAR(64)` | yes | ? | ? | Internal |

- Constraint `ck_outbox_state` uses `CHECK (((version > 0) AND (attempts >= 0) AND (replays >= 0) AND ((state)::text = ANY ((ARRAY['PENDING'::character varying, 'LEASED'::character varying, 'DONE'::character varying, 'DEAD'::character varying])::text[])) AND (((state)::text = 'LEASED'::text) = ((lease_id IS NOT NULL) AND (leased_until IS NOT NULL)))))`.
- Constraint `outbox_events_customer_id_fkey` uses `FOREIGN KEY (customer_id) REFERENCES customer_profiles(user_id)`.
- Constraint `outbox_events_store_id_fkey` uses `FOREIGN KEY (store_id) REFERENCES stores(id)`.
- Constraint `outbox_events_pkey` uses `PRIMARY KEY (id)`.
- Constraint `uq_outbox_event` uses `UNIQUE (aggregate_type, aggregate_id, version, event_type)`.
- Index `ix_outbox_due` uses `CREATE INDEX ix_outbox_due ON public.outbox_events USING btree (state, next_at)`.
- Index `outbox_events_pkey` uses `CREATE UNIQUE INDEX outbox_events_pkey ON public.outbox_events USING btree (id)`.
- Index `uq_outbox_event` uses `CREATE UNIQUE INDEX uq_outbox_event ON public.outbox_events USING btree (aggregate_type, aggregate_id, version, event_type)`.
- Mutability guard `CREATE TRIGGER notifications_immutable BEFORE DELETE OR UPDATE ON outbox_events FOR EACH ROW EXECUTE FUNCTION protect_commerce_snapshot('state', 'attempts', 'replays', 'next_at', 'lease_id', 'leased_until', 'finished_at', 'last_error')`.
- Mutability guard `CREATE TRIGGER notifications_no_truncate BEFORE TRUNCATE ON outbox_events FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()`.

### `support_case_decisions`

Support case decisions. Owned by `customer_support`. Related migrations `0022`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `case_id` | `UUID` | no | ? | FK | Internal |
| `actor_id` | `UUID` | no | ? | FK | Internal |
| `kind` | `VARCHAR(20)` | no | ? | ? | Internal |
| `reason` | `VARCHAR(500)` | no | ? | ? | Internal |
| `refund_id` | `UUID` | yes | ? | FK | Internal |
| `request_id` | `UUID` | no | ? | ? | Internal |
| `created_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |

- Constraint `ck_support_case_decision_kind` uses `CHECK (((kind)::text = ANY ((ARRAY['REFUND'::character varying, 'OFFLINE_REFUND'::character varying, 'EXPLANATION'::character varying, 'RETURN_REVIEWED'::character varying])::text[])))`.
- Constraint `support_case_decisions_actor_id_fkey` uses `FOREIGN KEY (actor_id) REFERENCES users(id)`.
- Constraint `support_case_decisions_case_id_fkey` uses `FOREIGN KEY (case_id) REFERENCES support_cases(id)`.
- Constraint `support_case_decisions_refund_id_fkey` uses `FOREIGN KEY (refund_id) REFERENCES payment_refund_requests(id)`.
- Constraint `support_case_decisions_pkey` uses `PRIMARY KEY (id)`.
- Constraint `support_case_decisions_refund_id_key` uses `UNIQUE (refund_id)`.
- Index `ix_support_case_decisions_case_id` uses `CREATE INDEX ix_support_case_decisions_case_id ON public.support_case_decisions USING btree (case_id)`.
- Index `support_case_decisions_pkey` uses `CREATE UNIQUE INDEX support_case_decisions_pkey ON public.support_case_decisions USING btree (id)`.
- Index `support_case_decisions_refund_id_key` uses `CREATE UNIQUE INDEX support_case_decisions_refund_id_key ON public.support_case_decisions USING btree (refund_id)`.
- Mutability guard `CREATE TRIGGER business_append_only BEFORE DELETE OR UPDATE OR TRUNCATE ON support_case_decisions FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()`.

### `support_case_events`

Support case events. Owned by `customer_support`. Related migrations `0022`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `case_id` | `UUID` | no | ? | FK | Internal |
| `actor_id` | `UUID` | no | ? | FK | Internal |
| `from_state` | `VARCHAR(24)` | yes | ? | ? | Internal |
| `to_state` | `VARCHAR(24)` | no | ? | ? | Internal |
| `reason` | `VARCHAR(120)` | no | ? | ? | Internal |
| `request_id` | `UUID` | no | ? | ? | Internal |
| `created_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |

- Constraint `support_case_events_actor_id_fkey` uses `FOREIGN KEY (actor_id) REFERENCES users(id)`.
- Constraint `support_case_events_case_id_fkey` uses `FOREIGN KEY (case_id) REFERENCES support_cases(id)`.
- Constraint `support_case_events_pkey` uses `PRIMARY KEY (id)`.
- Index `ix_support_case_events_case_id` uses `CREATE INDEX ix_support_case_events_case_id ON public.support_case_events USING btree (case_id)`.
- Index `support_case_events_pkey` uses `CREATE UNIQUE INDEX support_case_events_pkey ON public.support_case_events USING btree (id)`.
- Mutability guard `CREATE TRIGGER business_append_only BEFORE DELETE OR UPDATE OR TRUNCATE ON support_case_events FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()`.

### `support_case_messages`

Support case messages. Owned by `customer_support`. Related migrations `0022`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `case_id` | `UUID` | no | ? | FK | Internal |
| `author_id` | `UUID` | no | ? | FK | Internal |
| `visibility` | `VARCHAR(10)` | no | ? | ? | Internal |
| `message` | `VARCHAR(2000)` | no | ? | ? | Personal or restricted operational data |
| `created_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |

- Constraint `ck_support_case_visibility` uses `CHECK (((visibility)::text = ANY ((ARRAY['CUSTOMER'::character varying, 'INTERNAL'::character varying])::text[])))`.
- Constraint `support_case_messages_author_id_fkey` uses `FOREIGN KEY (author_id) REFERENCES users(id)`.
- Constraint `support_case_messages_case_id_fkey` uses `FOREIGN KEY (case_id) REFERENCES support_cases(id)`.
- Constraint `support_case_messages_pkey` uses `PRIMARY KEY (id)`.
- Index `ix_support_case_messages_case_id` uses `CREATE INDEX ix_support_case_messages_case_id ON public.support_case_messages USING btree (case_id)`.
- Index `support_case_messages_pkey` uses `CREATE UNIQUE INDEX support_case_messages_pkey ON public.support_case_messages USING btree (id)`.
- Mutability guard `CREATE TRIGGER business_append_only BEFORE DELETE OR UPDATE OR TRUNCATE ON support_case_messages FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()`.

### `support_cases`

Support cases. Owned by `customer_support`. Related migrations `0022`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `order_id` | `UUID` | no | ? | FK | Internal |
| `store_id` | `UUID` | no | ? | FK | Internal |
| `customer_id` | `UUID` | no | ? | FK | Internal |
| `order_item_id` | `UUID` | yes | ? | FK | Internal |
| `handler_id` | `UUID` | yes | ? | FK | Internal |
| `category` | `VARCHAR(24)` | no | ? | ? | Internal |
| `state` | `VARCHAR(24)` | no | `'OPEN'::character varying` | ? | Internal |
| `revision` | `INTEGER` | no | `1` | ? | Internal |
| `created_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |

- Constraint `ck_support_case_state` uses `CHECK (((revision > 0) AND ((state)::text = ANY ((ARRAY['OPEN'::character varying, 'UNDER_REVIEW'::character varying, 'WAITING_CUSTOMER'::character varying, 'RESOLUTION_PROPOSED'::character varying, 'ESCALATED'::character varying, 'RESOLVED'::character varying, 'CLOSED'::character varying])::text[]))))`.
- Constraint `support_cases_customer_id_fkey` uses `FOREIGN KEY (customer_id) REFERENCES customer_profiles(user_id)`.
- Constraint `support_cases_handler_id_fkey` uses `FOREIGN KEY (handler_id) REFERENCES users(id)`.
- Constraint `support_cases_order_id_store_id_fkey` uses `FOREIGN KEY (order_id, store_id) REFERENCES orders(id, store_id)`.
- Constraint `support_cases_order_item_id_fkey` uses `FOREIGN KEY (order_item_id) REFERENCES order_items(id)`.
- Constraint `support_cases_pkey` uses `PRIMARY KEY (id)`.
- Index `ix_support_case_customer` uses `CREATE INDEX ix_support_case_customer ON public.support_cases USING btree (customer_id, id)`.
- Index `ix_support_case_store_state` uses `CREATE INDEX ix_support_case_store_state ON public.support_cases USING btree (store_id, state, id)`.
- Index `support_cases_pkey` uses `CREATE UNIQUE INDEX support_cases_pkey ON public.support_cases USING btree (id)`.
- Mutability guard `CREATE TRIGGER business_immutable BEFORE DELETE OR UPDATE ON support_cases FOR EACH ROW EXECUTE FUNCTION protect_commerce_snapshot('state', 'revision', 'handler_id')`.
- Mutability guard `CREATE TRIGGER business_no_truncate BEFORE TRUNCATE ON support_cases FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()`.

### `support_offline_refunds`

Support offline refunds. Owned by `customer_support`. Related migrations `0022`.

| Column | PostgreSQL type | Nullable | Default | Key | Classification |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | no | ? | PK | Internal |
| `case_id` | `UUID` | no | ? | FK | Internal |
| `order_id` | `UUID` | no | ? | FK | Internal |
| `requested_by` | `UUID` | no | ? | FK | Internal |
| `confirmed_by` | `UUID` | yes | ? | FK | Internal |
| `amount_paise` | `BIGINT` | no | ? | ? | Financial |
| `payout_ref` | `VARCHAR(96)` | yes | ? | ? | Restricted provider or storage reference |
| `confirmed_at` | `TIMESTAMP WITH TIME ZONE` | yes | ? | ? | Internal |
| `requested_at` | `TIMESTAMP WITH TIME ZONE` | no | `now()` | ? | Internal |

- Constraint `ck_support_offline_refund_settlement` uses `CHECK (((amount_paise > 0) AND (((confirmed_by IS NULL) AND (confirmed_at IS NULL) AND (payout_ref IS NULL)) OR ((confirmed_by IS NOT NULL) AND (confirmed_at IS NOT NULL) AND (payout_ref IS NOT NULL)))))`.
- Constraint `support_offline_refunds_case_id_fkey` uses `FOREIGN KEY (case_id) REFERENCES support_cases(id)`.
- Constraint `support_offline_refunds_confirmed_by_fkey` uses `FOREIGN KEY (confirmed_by) REFERENCES users(id)`.
- Constraint `support_offline_refunds_order_id_fkey` uses `FOREIGN KEY (order_id) REFERENCES orders(id)`.
- Constraint `support_offline_refunds_requested_by_fkey` uses `FOREIGN KEY (requested_by) REFERENCES users(id)`.
- Constraint `support_offline_refunds_pkey` uses `PRIMARY KEY (id)`.
- Constraint `support_offline_refunds_payout_ref_key` uses `UNIQUE (payout_ref)`.
- Index `ix_support_offline_refunds_case_id` uses `CREATE INDEX ix_support_offline_refunds_case_id ON public.support_offline_refunds USING btree (case_id)`.
- Index `ix_support_offline_refunds_order_id` uses `CREATE INDEX ix_support_offline_refunds_order_id ON public.support_offline_refunds USING btree (order_id)`.
- Index `support_offline_refunds_payout_ref_key` uses `CREATE UNIQUE INDEX support_offline_refunds_payout_ref_key ON public.support_offline_refunds USING btree (payout_ref)`.
- Index `support_offline_refunds_pkey` uses `CREATE UNIQUE INDEX support_offline_refunds_pkey ON public.support_offline_refunds USING btree (id)`.
- Mutability guard `CREATE TRIGGER business_immutable BEFORE DELETE OR UPDATE ON support_offline_refunds FOR EACH ROW EXECUTE FUNCTION protect_commerce_snapshot('confirmed_by', 'confirmed_at', 'payout_ref')`.
- Mutability guard `CREATE TRIGGER business_no_truncate BEFORE TRUNCATE ON support_offline_refunds FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()`.
