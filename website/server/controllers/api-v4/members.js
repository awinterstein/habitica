// import worker from '../../libs/worker';
import deleteUserData from '../../libs/deleteUserData';
import { NotFound } from '../../libs/errors';
import { model as User } from '../../models/user';
import { authWithHeaders } from '../../middlewares/auth';
import { ensurePermission } from '../../middlewares/ensureAccessRight';
import { ensureAdminPanelEnabled } from '../../middlewares/ensureAdminPanelEnabled';
import { TransactionModel as Transaction } from '../../models/transaction';

const api = {};

/**
 * @api {get} /api/v4/members/:memberId/purchase-history Get members purchase history
 * @apiName MemberGetPurchaseHistory
 * @apiGroup Member
 *
 */
api.purchaseHistory = {
  method: 'GET',
  middlewares: [ensureAdminPanelEnabled, authWithHeaders(), ensurePermission('userSupport')],
  url: '/members/:memberId/purchase-history',
  async handler (req, res) {
    req.checkParams('memberId', res.t('memberIdRequired')).notEmpty().isUUID();
    const validationErrors = req.validationErrors();
    if (validationErrors) throw validationErrors;
    let transactions = await Transaction
      .find({ userId: req.params.memberId })
      .sort({ createdAt: -1 })
      .lean()
      .exec();

    if (!res.locals.user.hasPermission('userSupport')) {
      transactions = transactions.filter(t => t.transactionType !== 'create_bank_challenge');
    }

    res.respond(200, transactions);
  },
};

/**
 * @api {delete} /api/v4/members/:memberId Delete a user
 * @apiName DeleteMember
 * @apiGroup Member
 *
 */
api.deleteMember = {
  method: 'DELETE',
  middlewares: [ensureAdminPanelEnabled, authWithHeaders(), ensurePermission('userSupport')],
  url: '/members/:memberId',
  async handler (req, res) {
    req.checkParams('memberId', res.t('memberIdRequired')).notEmpty().isUUID();
    req.checkQuery('deleteAccount').optional().isIn(['true', 'false']);
    req.checkQuery('deleteAmplitude').optional().isIn(['true', 'false']);
    const validationErrors = req.validationErrors();
    if (validationErrors) throw validationErrors;
    // The upstream project hands this to a worker server, which is not available here.
    // Amplitude data does not exist on self-hosted instances, so only the account is deleted.
    if (req.query.deleteAccount === 'true') {
      const member = await User.findById(req.params.memberId).exec();
      if (!member) throw new NotFound(res.t('userWithIDNotFound', { userId: req.params.memberId }));
      await deleteUserData(member);
    }
    /*
    await worker.sendJob('deleteUser', {
      identifier: req.params.memberId,
      data: {
        userId: req.params.memberId,
        deleteAccount: req.query.deleteAccount === 'true',
        deleteAmplitude: req.query.deleteAmplitude === 'true',
      },
    });
    */
    res.respond(200, {});
  },
};

export default api;
