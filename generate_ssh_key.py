#!/usr/bin/env python3
"""
Generate SSH key pair using Python
"""
from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric import rsa
from cryptography.hazmat.backends import default_backend
import os

def generate_ssh_key(key_name="id_rsa", key_size=4096, passphrase=None):
    """
    Generate an SSH key pair (private and public keys)
    
    Args:
        key_name: Base name for the key files (default: id_rsa)
        key_size: Size of the RSA key in bits (default: 4096)
        passphrase: Optional passphrase to encrypt the private key
    """
    # Generate private key
    private_key = rsa.generate_private_key(
        public_exponent=65537,
        key_size=key_size,
        backend=default_backend()
    )
    
    # Determine encryption algorithm
    if passphrase:
        encryption_algorithm = serialization.BestAvailableEncryption(passphrase.encode())
    else:
        encryption_algorithm = serialization.NoEncryption()
    
    # Serialize private key
    private_key_pem = private_key.private_bytes(
        encoding=serialization.Encoding.PEM,
        format=serialization.PrivateFormat.OpenSSH,
        encryption_algorithm=encryption_algorithm
    )
    
    # Generate public key
    public_key = private_key.public_key()
    public_key_openssh = public_key.public_bytes(
        encoding=serialization.Encoding.OpenSSH,
        format=serialization.PublicFormat.OpenSSH
    )
    
    # Save private key
    private_key_path = f"{key_name}"
    with open(private_key_path, 'wb') as f:
        f.write(private_key_pem)
    os.chmod(private_key_path, 0o600)
    
    # Save public key
    public_key_path = f"{key_name}.pub"
    with open(public_key_path, 'wb') as f:
        f.write(public_key_openssh)
    os.chmod(public_key_path, 0o644)
    
    print(f"SSH key pair generated successfully!")
    print(f"Private key: {private_key_path}")
    print(f"Public key: {public_key_path}")
    print(f"\nPublic key content:")
    print(public_key_openssh.decode())
    
    return private_key_path, public_key_path

if __name__ == "__main__":
    # Generate SSH key without passphrase
    # To add a passphrase, use: generate_ssh_key(passphrase="your_secure_passphrase")
    generate_ssh_key(key_name="id_rsa", key_size=4096)
