resource "aws_vpc" "databricks" {
  cidr_block           = "10.0.0.0/16"
  enable_dns_hostnames = true
  enable_dns_support   = true

  tags = {
    Name = "databricks-vpc"
  }
}

resource "aws_internet_gateway" "databricks" {
  vpc_id = aws_vpc.databricks.id

  tags = {
    Name = "databricks-igw"
  }
}

resource "aws_subnet" "public" {
  vpc_id                  = aws_vpc.databricks.id
  cidr_block              = "10.0.1.0/24"
  availability_zone       = "${var.region}a"
  map_public_ip_on_launch = true

  tags = {
    Name = "databricks-public"
  }
}

resource "aws_subnet" "private_a" {
  vpc_id            = aws_vpc.databricks.id
  cidr_block        = "10.0.2.0/24"
  availability_zone = "${var.region}a"

  tags = {
    Name = "databricks-private-a"
  }
}

resource "aws_subnet" "private_b" {
  vpc_id            = aws_vpc.databricks.id
  cidr_block        = "10.0.3.0/24"
  availability_zone = "${var.region}b"

  tags = {
    Name = "databricks-private-b"
  }
}

resource "aws_eip" "nat" {
  domain = "vpc"

  tags = {
    Name = "databricks-nat-eip"
  }
}

resource "aws_nat_gateway" "databricks" {
  allocation_id = aws_eip.nat.id
  subnet_id     = aws_subnet.public.id

  tags = {
    Name = "databricks-nat"
  }

  depends_on = [aws_internet_gateway.databricks]
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.databricks.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.databricks.id
  }

  tags = {
    Name = "databricks-public-rt"
  }
}

resource "aws_route_table_association" "public" {
  subnet_id      = aws_subnet.public.id
  route_table_id = aws_route_table.public.id
}

resource "aws_route_table" "private" {
  vpc_id = aws_vpc.databricks.id

  route {
    cidr_block     = "0.0.0.0/0"
    nat_gateway_id = aws_nat_gateway.databricks.id
  }

  tags = {
    Name = "databricks-private-rt"
  }
}

resource "aws_route_table_association" "private_a" {
  subnet_id      = aws_subnet.private_a.id
  route_table_id = aws_route_table.private.id
}

resource "aws_route_table_association" "private_b" {
  subnet_id      = aws_subnet.private_b.id
  route_table_id = aws_route_table.private.id
}

resource "aws_security_group" "databricks" {
  name        = "databricks-sg"
  description = "Security group for Databricks clusters"
  vpc_id      = aws_vpc.databricks.id

  tags = {
    Name = "databricks-sg"
  }
}

resource "aws_security_group_rule" "ingress_self_tcp" {
  type              = "ingress"
  from_port         = 0
  to_port           = 65535
  protocol          = "tcp"
  security_group_id = aws_security_group.databricks.id
  self              = true
}

resource "aws_security_group_rule" "ingress_self_udp" {
  type              = "ingress"
  from_port         = 0
  to_port           = 65535
  protocol          = "udp"
  security_group_id = aws_security_group.databricks.id
  self              = true
}

resource "aws_security_group_rule" "egress_all" {
  type              = "egress"
  from_port         = 0
  to_port           = 0
  protocol          = "-1"
  cidr_blocks       = ["0.0.0.0/0"]
  security_group_id = aws_security_group.databricks.id
}

resource "databricks_mws_networks" "this" {
  provider           = databricks.mws
  account_id         = var.databricks_account_id
  network_name       = "${var.prefix}-network"
  security_group_ids = [aws_security_group.databricks.id]
  subnet_ids         = [aws_subnet.private_a.id, aws_subnet.private_b.id]
  vpc_id             = aws_vpc.databricks.id
}
