CREATE TABLE IF NOT EXISTS `fuel_history` (
  `id` INT NOT NULL AUTO_INCREMENT,
  `citizenid` VARCHAR(50) NOT NULL,
  `plate` VARCHAR(20) NOT NULL,
  `liters` INT NOT NULL,
  `price` INT NOT NULL,
  `timestamp` INT NOT NULL,
  PRIMARY KEY (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `vehicle_fuel` (
  `plate` VARCHAR(16) PRIMARY KEY,
  `fuel` FLOAT NOT NULL DEFAULT 100
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `gas_stations` (
  `id` INT NOT NULL AUTO_INCREMENT,
  `name` VARCHAR(50) NOT NULL,
  `x` FLOAT NOT NULL,
  `y` FLOAT NOT NULL,
  `z` FLOAT NOT NULL,
  `is_private` BOOLEAN NOT NULL DEFAULT FALSE,
  `owner_citizenid` VARCHAR(50) DEFAULT NULL,
  `price_benzin` FLOAT DEFAULT NULL,
  `price_diesel` FLOAT DEFAULT NULL,
  `price_elektro` FLOAT DEFAULT NULL,
  PRIMARY KEY (`id`),
  UNIQUE KEY `location` (`x`, `y`, `z`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4; 