# Environment variables and PATH configuration

# Go
if [ -d $HOME/go/bin ]; then
  export GOPATH=$HOME/go
  export PATH=$HOME/go/bin:$PATH
fi

# Rust (rustup)
if [ -d $HOME/.cargo/bin ]; then
  export PATH=$HOME/.cargo/bin:$PATH
fi

# Ruby
if [ -d "/opt/homebrew/opt/ruby/bin" ]; then
  export PATH=/opt/homebrew/opt/ruby/bin:$PATH
  export PATH=`gem environment gemdir`/bin:$PATH
fi

# MySQL client
if [ -d "/opt/homebrew/opt/mysql-client/bin" ]; then
  export PATH=/opt/homebrew/opt/mysql-client/bin:$PATH
fi
