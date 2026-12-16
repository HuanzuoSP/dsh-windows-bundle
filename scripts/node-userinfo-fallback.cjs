'use strict'

const os = require('node:os')
const nativeUserInfo = os.userInfo.bind(os)

os.userInfo = function userInfoWithWindowsFallback(options) {
  try {
    return nativeUserInfo(options)
  } catch (error) {
    if (error?.code !== 'ERR_SYSTEM_ERROR' || error?.info?.syscall !== 'uv_os_get_passwd') {
      throw error
    }

    return {
      uid: -1,
      gid: -1,
      username: process.env.USERNAME || process.env.USER || 'windows-user',
      homedir: process.env.USERPROFILE || os.homedir(),
      shell: null,
    }
  }
}
