export default ({ env }) => {
  return {
    upload: {
      config: {
        providerOptions: {
          localServer: {
            maxage: 300000
          }
        },
        sizeLimit: 1000000 // 1MB limit per SRS
      }
    },
    'users-permissions': {
      config: {
        jwt: {
          expiresIn: env('JWT_EXPIRES_IN', '7d')
        }
      }
    }
  };
};
