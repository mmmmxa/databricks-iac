data "aws_ami" "ubuntu" {
  most_recent = true

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }

  owners = ["099720109477"] # Canonical's official AWS account ID
}

# --- Networking: dedicated public subnet for this instance ---

resource "aws_subnet" "test_stand" {
  vpc_id                  = aws_vpc.databricks.id # <-- adjust to your actual VPC resource
  cidr_block              = "10.0.4.0/24"         # <-- adjust to fit your VPC's CIDR, avoid overlap
  availability_zone       = "eu-central-1a"       # <-- adjust to your region/AZ
  map_public_ip_on_launch = true

  tags = {
    Name = "test-stand-public"
  }
}

resource "aws_route_table" "test_stand" {
  vpc_id = aws_vpc.databricks.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.databricks.id
  }

  tags = {
    Name = "test-stand-public-rt"
  }
}

resource "aws_route_table_association" "test_stand" {
  subnet_id      = aws_subnet.test_stand.id
  route_table_id = aws_route_table.test_stand.id
}

# --- Security group: SSH, HTTP, and custom port range ---

resource "aws_security_group" "test_stand" {
  name        = "test-stand-sg"
  description = "SSH, HTTP, and 1000-10000 access for test-stand"
  vpc_id      = aws_vpc.databricks.id

  ingress {
    description = "SSH"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"] # <-- tighten to your IP/32 if possible
  }

  ingress {
    description = "HTTP"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "Custom port range"
    from_port   = 1000
    to_port     = 10000
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"] # <-- tighten if this doesn't need to be world-open
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "test-stand-sg"
  }
}

# --- Instance ---

resource "aws_instance" "test_stand" {
  ami           = data.aws_ami.ubuntu.id
  instance_type = "c5.2xlarge" # 8 vCPU, 16 GB RAM

  key_name = "default"

  subnet_id                   = aws_subnet.test_stand.id
  vpc_security_group_ids      = [aws_security_group.test_stand.id]
  associate_public_ip_address = true

  iam_instance_profile = aws_iam_instance_profile.ec2_profile.name

  root_block_device {
    volume_size = 100
    volume_type = "gp3"
  }

  tags = {
    Name = "test-stand"
  }
}

