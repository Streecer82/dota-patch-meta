create schema if not exists raw_opendota;

CREATE TABLE raw_opendota.heroes(loaded_at TIMESTAMP, endpoint VARCHAR, request_params VARCHAR, response JSON);

CREATE TABLE raw_opendota.items(loaded_at TIMESTAMP, endpoint VARCHAR, request_params VARCHAR, response JSON);

CREATE TABLE raw_opendota.leagues(loaded_at TIMESTAMP, endpoint VARCHAR, request_params VARCHAR, response JSON);

CREATE TABLE raw_opendota.match_detail_failures(failed_at TIMESTAMP, match_id BIGINT, "error" VARCHAR);

CREATE TABLE raw_opendota.match_details(loaded_at TIMESTAMP, endpoint VARCHAR, request_params VARCHAR, response JSON);

CREATE TABLE raw_opendota.match_list_checkpoints(completed_at TIMESTAMP, newest_match_id BIGINT);

CREATE TABLE raw_opendota.match_sample(match_id BIGINT, patch_id BIGINT, patch_name VARCHAR, match_started_utc TIMESTAMP, sample_seed INTEGER, sampled_at TIMESTAMP);

CREATE TABLE raw_opendota.patches(loaded_at TIMESTAMP, endpoint VARCHAR, request_params VARCHAR, response JSON);

CREATE TABLE raw_opendota.pro_matches(loaded_at TIMESTAMP, endpoint VARCHAR, request_params VARCHAR, response JSON);
