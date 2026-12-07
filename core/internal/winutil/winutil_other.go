//go:build !windows

package winutil

import "errors"

func IsElevated() bool          { return false }
func IsProcessAlive(pid int) bool { return pid > 0 }

type JobObject struct{}

func NewKillOnCloseJob() (*JobObject, error) { return &JobObject{}, nil }
func (j *JobObject) AssignPID(int) error     { return nil }
func (j *JobObject) Close() error            { return nil }
func LaunchElevated(string, []string) error {
	return errors.New("elevation is only supported on Windows")
}

func GetStartupEnabled(string) (bool, error) { return false, nil }
func SetStartupEnabled(string, string, bool) error {
	return errors.New("startup registration is only supported on Windows")
}
func ListProcessNames() ([]string, error) { return []string{}, nil }
