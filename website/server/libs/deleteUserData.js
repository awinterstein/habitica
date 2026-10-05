import { basicFields as basicGroupFields, model as Group } from '../models/group';
import * as Tasks from '../models/task';

// Deletes a user and the related data directly in the server process.
// The upstream project delegates this to a separate worker server, which self-hosted
// instances usually do not have.
export default async function deleteUserData (user) {
  const types = ['party', 'guilds'];
  const groupFields = basicGroupFields.concat(' leader memberCount purchased');
  const groupsUserIsMemberOf = await Group.getGroups({ user, types, groupFields });
  await Promise.all(groupsUserIsMemberOf.map(group => group.leave(user, 'remove-all')));
  await Tasks.Task.deleteMany({ userId: user._id }).exec();
  await user.deleteOne();
}
