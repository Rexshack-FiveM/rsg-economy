CREATE TABLE IF NOT EXISTS rsg_economy_state (
    name VARCHAR(40) NOT NULL PRIMARY KEY,
    value VARCHAR(100) NOT NULL
);
CREATE TABLE IF NOT EXISTS rsg_economy_demand (
    item VARCHAR(60) NOT NULL PRIMARY KEY,
    factor DOUBLE NOT NULL
);
CREATE TABLE IF NOT EXISTS rsg_economy_ledger (
    id BIGINT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    kind VARCHAR(3) NOT NULL,
    account VARCHAR(12) NOT NULL,
    amount BIGINT NOT NULL,
    source VARCHAR(60) NOT NULL,
    reason VARCHAR(60) NOT NULL,
    citizenid VARCHAR(12) NOT NULL,
    created INT NOT NULL,
    KEY created (created),
    KEY source (source)
);
CREATE TABLE IF NOT EXISTS rsg_economy_history (
    created INT NOT NULL PRIMARY KEY,
    cash BIGINT NOT NULL,
    bank BIGINT NOT NULL,
    treasury BIGINT NOT NULL,
    characters INT NOT NULL,
    held BIGINT NOT NULL DEFAULT 0
);
CREATE TABLE IF NOT EXISTS rsg_economy_auto (
    id INT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    created INT NOT NULL,
    name VARCHAR(40) NOT NULL,
    old DOUBLE NOT NULL,
    new DOUBLE NOT NULL,
    status VARCHAR(10) NOT NULL,
    info VARCHAR(255) NOT NULL,
    changed INT NOT NULL,
    who VARCHAR(60) NOT NULL DEFAULT '',
    KEY status (status)
);
