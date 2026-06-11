  CREATE TABLE IF NOT EXISTS "users_table" (
      id SERIAL,
      first_name VARCHAR(255) NOT NULL,
      last_name VARCHAR(255) NOT NULL,
      user_name VARCHAR(50) NOT NULL UNIQUE,
      password VARCHAR NOT NULL,
      email VARCHAR(255) NOT NULL UNIQUE,
      role INT NOT NULL DEFAULT 0,
      enable_emails BOOLEAN NOT NULL DEFAULT false,
      disable_login BOOLEAN NOT NULL DEFAULT false,
      created_on TIMESTAMPTZ NOT NULL DEFAULT NOW()
  );

  CREATE TABLE IF NOT EXISTS "machines_table" (
      id SERIAL,
      wegid VARCHAR NOT NULL,
      state VARCHAR NOT NULL,
      district VARCHAR NOT NULL,
      area VARCHAR NOT NULL,
      sub_area VARCHAR NOT NULL,
      feeder_number INT NOT NULL,
      iot_sim_number VARCHAR,
      device_id VARCHAR,
      created_on TIMESTAMPTZ NOT NULL DEFAULT NOW()
  );

