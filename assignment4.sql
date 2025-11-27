-- auto-generated definition
create
database identifier;
--Part 1
DROP TABLE IF EXISTS games_raw;
DROP TABLE IF EXISTS games_parsed;
DROP TABLE IF EXISTS games_final;

CREATE TABLE games_raw AS
SELECT *
FROM read_json_auto(
  '/Users/mac/steam_data/steam_games.json',
  maximum_object_size = 134217728
);

CREATE TABLE games_parsed AS
SELECT g.*
FROM games_raw,
     UNNEST(games) AS t(g);

DROP TABLE IF EXISTS games_final;
CREATE TABLE games_final AS
SELECT
    g.appid,
    g.name_from_applist AS game_name,

    g.app_details.data.type AS type,
    g.app_details.data.is_free AS is_free,
    g.app_details.data.required_age AS required_age,
    g.app_details.data.controller_support AS controller_support,

    g.app_details.data.release_date.date AS release_date,
    substr(g.app_details.data.release_date.date, -4) AS release_year,

    g.app_details.data.platforms.windows AS windows,
    g.app_details.data.platforms.mac AS mac,
    g.app_details.data.platforms.linux AS linux,

    g.app_details.data.price_overview.final / 100.0 AS price,
    g.app_details.data.price_overview.initial / 100.0 AS initial_price,
    g.app_details.data.price_overview.currency AS currency,
    g.app_details.data.price_overview.discount_percent AS discount_percent,

    g.app_details.data.recommendations.total AS steam_review_count,
    g.app_details.data.metacritic.score AS metacritic_score,

    gen.description AS genre,
    feat.description AS feature,
    lang AS supported_language,

    array_to_string(g.app_details.data.developers, ', ') AS developers,
    array_to_string(g.app_details.data.publishers, ', ') AS publishers

FROM games_parsed AS g
LEFT JOIN UNNEST(g.app_details.data.genres) AS u1(gen) ON TRUE
LEFT JOIN UNNEST(g.app_details.data.categories) AS u2(feat) ON TRUE
LEFT JOIN UNNEST(
    string_split(
        regexp_replace(g.app_details.data.supported_languages, '<[^>]*>', '', 'g'),
        ','
    )
) AS u3(lang) ON TRUE;


SELECT * FROM games_final LIMIT 50;

DROP TABLE IF EXISTS reviews_raw;
DROP TABLE IF EXISTS reviews_by_app;
DROP TABLE IF EXISTS reviews_final;

CREATE TABLE reviews_raw AS
SELECT *
FROM read_json_auto(
  '/Users/mac/steam_data/steam_2025_5k-dataset-reviews_20250901.json.gz',
  maximum_object_size = 134217728
);

CREATE TABLE reviews_by_app AS
SELECT
  app_rec.unnest AS app_struct
FROM reviews_raw
CROSS JOIN UNNEST(reviews) AS app_rec;

CREATE TABLE reviews_final AS
SELECT
    app_struct.appid                                           AS appid,

    app_struct.review_data.success                             AS api_success,
    app_struct.review_data.query_summary.num_reviews           AS app_num_reviews,
    app_struct.review_data.query_summary.review_score          AS app_review_score,
    app_struct.review_data.query_summary.review_score_desc     AS app_review_score_desc,
    app_struct.review_data.query_summary.total_positive        AS app_total_positive,
    app_struct.review_data.query_summary.total_negative        AS app_total_negative,
    app_struct.review_data.query_summary.total_reviews         AS app_total_reviews,

    review.unnest.recommendationid                             AS review_id,
    review.unnest."language"                                   AS language,
    review.unnest.review                                       AS review_text,

    review.unnest.voted_up                                     AS voted_up,
    review.unnest.votes_up                                     AS votes_up,
    review.unnest.votes_funny                                  AS votes_funny,
    review.unnest.comment_count                                AS comment_count,

    review.unnest.steam_purchase                               AS steam_purchase,
    review.unnest.received_for_free                            AS received_for_free,
    review.unnest.written_during_early_access                  AS early_access,
    review.unnest.primarily_steam_deck                         AS primarily_steam_deck,

    review.unnest.timestamp_created                            AS timestamp_created,
    review.unnest.timestamp_updated                            AS timestamp_updated,
    to_timestamp(review.unnest.timestamp_created)              AS created_at,
    to_timestamp(review.unnest.timestamp_updated)              AS updated_at,

    review.unnest.author.steamid                               AS author_steamid,
    review.unnest.author.num_games_owned                       AS author_games_owned,
    review.unnest.author.num_reviews                           AS author_reviews_count,
    review.unnest.author.playtime_forever                      AS playtime_forever,
    review.unnest.author.playtime_last_two_weeks               AS playtime_last_2w,
    review.unnest.author.playtime_at_review                    AS playtime_at_review

FROM reviews_by_app
CROSS JOIN UNNEST(app_struct.review_data.reviews) AS review;

SELECT * FROM reviews_final LIMIT 50;

--Part 2
--1. The number of paid games is significantly larger than free games in the dataset.
-- This indicates that the majority of games on the platform are distributed using a paid pricing model rather than being free.
SELECT CASE
    WHEN is_free THEN 'Free'
    ELSE 'Paid'
END AS pricing_type,
COUNT (DISTINCT appid) AS total_games
FROM games_final
GROUP BY pricing_type;

--2. The average playtime at the moment of leaving a review reflects how long users typically engage with a game before providing feedback.
SELECT AVG(playtime_at_review) AS avg_playtime_at_review
FROM reviews_final

--3.The most common game genres on the platform, showing which categories are most frequently produced by developers.
SELECT genre,
       COUNT(DISTINCT appid) as games_count
FROM games_final
WHERE genre is not null
GROUP BY genre
ORDER by games_count DESC
LIMIT 20;

--4. This identifies games with the highest user review scores, combining rating quality with overall review count for better reliability.
SELECT
    g.game_name,
    MAX(r.app_review_score) AS review_score,
    MAX(g.steam_review_count) AS total_reviews
FROM games_final g
JOIN reviews_final r ON g.appid = r.appid
WHERE r.app_review_score IS NOT NULL
GROUP BY g.game_name
ORDER BY review_score DESC
LIMIT 10;

--5. This shows which genres tend to have lower average prices, potentially reflecting more budget-friendly game categories.
SELECT
    genre,
    ROUND(AVG(price), 2) AS avg_price
FROM games_final
WHERE genre is not null
GROUP BY genre
ORDER BY avg_price ASC
LIMIT 10;

--6. The distribution reveals how games are spread across different operating system combinations, indicating a strong prevalence of Windows-only releases.
SELECT CASE
    WHEN windows and mac and linux then 'Window, Mac, Linux'
    WHEN windows and mac then 'Window, Mac'
    WHEN windows and linux then 'Window, Linux'
    WHEN windows then 'Windows only'
    WHEN mac then 'Mac only'
    WHEN linux then 'Linux only'
END AS operating_system,
COUNT(DISTINCT appid) as total_games
FROM games_final
GROUP BY operating_system
HAVING operating_system is not null
ORDER BY total_games DESC;

--7. This shows which languages are most often supported by games, indicating the main languages developers focus on for localization.
SELECT supported_language,
       COUNT(DISTINCT appid) AS frequency
FROM games_final
WHERE supported_language IS NOT NULL
GROUP BY supported_language
ORDER BY frequency DESC
LIMIT 10;





